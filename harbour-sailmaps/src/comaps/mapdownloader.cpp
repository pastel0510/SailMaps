#include "mapdownloader.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrl>

#include <algorithm>
#include <functional>

namespace {

QJsonObject readJson(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return QJsonObject();
    return QJsonDocument::fromJson(f.readAll()).object();
}

} // namespace

QStringList MapDownloader::defaultServers()
{
    return QStringList() << QStringLiteral("https://cdn-fi-1.comaps.app/")
                         << QStringLiteral("https://comaps.firewall-gateway.de/")
                         << QStringLiteral("https://comaps.openstreetmap.fr/")
                         << QStringLiteral("https://cdn-us-2.comaps.tech/")
                         << QStringLiteral("https://comaps-it1.unfoxo.it/");
}

MapDownloader::MapDownloader(const QString &dataDir,
                             const QString &mapsDir,
                             const QString &language,
                             const QByteArray &userAgent,
                             QObject *parent)
    : QObject(parent)
    , m_mapsDir(mapsDir)
    , m_userAgent(userAgent)
    , m_servers(defaultServers())
    , m_nam(new QNetworkAccessManager(this))
{
    // Names: the UI language, else English, else the id.
    const QJsonObject en = readJson(dataDir
                                    + QStringLiteral("/countries-strings/en.json/localize.json"));
    const QJsonObject local = readJson(dataDir + QStringLiteral("/countries-strings/") + language
                                       + QStringLiteral(".json/localize.json"));
    auto name = [&](const QString &id) {
        QString n = local.value(id).toString();
        if (n.isEmpty())
            n = en.value(id).toString();
        return n.isEmpty() ? QString(id).replace(QLatin1Char('_'), QLatin1Char(' ')) : n;
    };

    const QJsonObject root = readJson(dataDir + QStringLiteral("/countries.txt"));
    m_series = root.value(QStringLiteral("map_series")).toString();
    m_version = qint64(root.value(QStringLiteral("v")).toDouble());

    // countries.txt is a tree: {id, g: [children]} for groups, {id, s, sha1_base64} for maps.
    struct Walker
    {
        MapDownloader *self;
        std::function<QString(const QString &)> name;
        void walk(const QJsonObject &node, const QStringList &path)
        {
            const QString id = node.value(QStringLiteral("id")).toString();
            const QJsonArray children = node.value(QStringLiteral("g")).toArray();
            if (!children.isEmpty()) {
                for (const QJsonValue &c : children)
                    walk(c.toObject(), QStringList(path) << id);
                return;
            }
            Entry e;
            e.name = name(id);
            // path[0] is the root ("Countries"); the country is path[1], a
            // state or province path[2].
            if (path.size() > 1)
                e.group = name(path.at(1));
            if (path.size() > 2)
                e.group += QStringLiteral(" — ") + name(path.at(2));
            if (e.group.isEmpty())
                e.group = e.name;
            e.size = qint64(node.value(QStringLiteral("s")).toDouble());
            e.sha1 = QByteArray::fromBase64(
                node.value(QStringLiteral("sha1_base64")).toString().toLatin1());
            self->m_entries.insert(id, e);
        }
    } walker{this, name};
    walker.walk(root, QStringList());

    QStringList ids = m_entries.keys();
    std::sort(ids.begin(), ids.end(), [this](const QString &a, const QString &b) {
        const Entry &ea = m_entries[a], &eb = m_entries[b];
        int g = QString::localeAwareCompare(ea.group, eb.group);
        return g != 0 ? g < 0 : QString::localeAwareCompare(ea.name, eb.name) < 0;
    });
    for (const QString &id : ids) {
        const Entry &e = m_entries[id];
        QVariantMap m;
        m.insert(QStringLiteral("id"), id);
        m.insert(QStringLiteral("name"), e.name);
        m.insert(QStringLiteral("group"), e.group);
        m.insert(QStringLiteral("size"), e.size);
        m_catalogue.append(m);
    }
}

void MapDownloader::setServers(const QStringList &servers)
{
    QStringList s;
    for (const QString &v : servers)
        if (!v.trimmed().isEmpty())
            s << v.trimmed();
    if (s.isEmpty())
        s = defaultServers();
    if (s == m_servers)
        return;
    m_servers = s;
    emit serversChanged();
}

QString MapDownloader::urlFor(const QString &id, int server) const
{
    if (m_servers.isEmpty())
        return QString();
    QString base = m_servers.at(qBound(0, server, m_servers.size() - 1));
    if (!base.endsWith(QLatin1Char('/')))
        base += QLatin1Char('/');
    return base + QStringLiteral("maps/") + m_series + QLatin1Char('/') + QString::number(m_version)
           + QLatin1Char('/')
           + QString::fromLatin1(QUrl::toPercentEncoding(id + QStringLiteral(".mwm")));
}

QString MapDownloader::nameOf(const QString &id) const
{
    return m_entries.contains(id) ? m_entries.value(id).name : id;
}

qint64 MapDownloader::sizeOf(const QString &id) const
{
    return m_entries.value(id).size;
}

void MapDownloader::download(const QString &id)
{
    if (!m_entries.contains(id) || id == m_current || m_queue.contains(id))
        return;
    m_queue.append(id);
    emit stateChanged();
    if (m_current.isEmpty())
        next();
}

void MapDownloader::cancel(const QString &id)
{
    if (m_queue.removeAll(id))
        emit stateChanged();
    if (id != m_current)
        return;
    if (m_reply) {
        m_reply->disconnect(this);
        m_reply->abort();
        m_reply->deleteLater();
    }
    m_file.remove();
    m_current.clear();
    emit stateChanged();
    next();
}

bool MapDownloader::remove(const QString &id)
{
    if (id == m_current)
        cancel(id);
    bool ok = QFile::remove(m_mapsDir + QLatin1Char('/') + id + QStringLiteral(".mwm"));
    if (ok)
        emit mapsChanged();
    return ok;
}

void MapDownloader::next()
{
    if (!m_current.isEmpty() || m_queue.isEmpty())
        return;
    m_current = m_queue.takeFirst();
    m_server = 0;
    emit stateChanged();
    start();
}

void MapDownloader::start()
{
    QDir().mkpath(m_mapsDir);
    m_file.close();
    m_file.setFileName(m_mapsDir + QLatin1Char('/') + m_current + QStringLiteral(".mwm.download"));
    if (!m_file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        fail(tr("Cannot write %1").arg(m_file.fileName()));
        return;
    }
    m_hash.reset();
    m_received = 0;
    m_total = m_entries.value(m_current).size;
    emit progressChanged();

    QNetworkRequest req{QUrl(urlFor(m_current, m_server))};
    req.setRawHeader("User-Agent", m_userAgent);
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    m_reply = m_nam->get(req);
    connect(m_reply, &QNetworkReply::readyRead, this, &MapDownloader::onReadyRead);
    connect(m_reply, &QNetworkReply::downloadProgress, this, &MapDownloader::onProgress);
    connect(m_reply, &QNetworkReply::finished, this, &MapDownloader::onFinished);
}

void MapDownloader::onReadyRead()
{
    if (!m_reply)
        return;
    const QByteArray data = m_reply->readAll();
    m_hash.addData(data);
    if (m_file.write(data) != data.size()) {
        QNetworkReply *r = m_reply;
        m_reply = nullptr;
        r->disconnect(this);
        r->abort();
        r->deleteLater();
        fail(tr("Not enough space for the map"));
    }
}

void MapDownloader::onProgress(qint64 received, qint64 total)
{
    m_received = received;
    if (total > 0)
        m_total = total;
    emit progressChanged();
}

void MapDownloader::onFinished()
{
    if (!m_reply)
        return;
    onReadyRead(); // anything left in the buffer
    QNetworkReply *reply = m_reply;
    if (!reply)
        return; // the write failed
    reply->deleteLater();
    m_reply = nullptr;
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (reply->error() != QNetworkReply::NoError || status != 200) {
        // Another mirror may have it.
        if (m_server + 1 < m_servers.size()) {
            ++m_server;
            start();
            return;
        }
        if (status == 404)
            fail(tr("The map server does not have this map"));
        else if (status > 0)
            fail(tr("The map server answered %1").arg(status));
        else
            fail(reply->errorString());
        return;
    }
    m_file.close();
    const Entry e = m_entries.value(m_current);
    if (m_file.size() != e.size || (!e.sha1.isEmpty() && m_hash.result() != e.sha1)) {
        fail(tr("The downloaded map is damaged"));
        return;
    }
    const QString target = m_mapsDir + QLatin1Char('/') + m_current + QStringLiteral(".mwm");
    QFile::remove(target);
    if (!m_file.rename(target)) {
        fail(tr("Cannot write %1").arg(target));
        return;
    }
    const QString id = m_current;
    m_current.clear();
    emit stateChanged();
    emit mapsChanged();
    emit finished(id);
    next();
}

void MapDownloader::fail(const QString &message)
{
    m_file.close();
    m_file.remove();
    const QString id = m_current;
    m_current.clear();
    emit stateChanged();
    emit failed(id, message);
    next();
}
