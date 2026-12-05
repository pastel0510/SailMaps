#include "voicedownloader.h"

#include "pipervoice.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QUrl>

#include <algorithm>

namespace {

QString languageOf(const QString &locale)
{
    QString l = locale;
    l.replace(QLatin1Char('-'), QLatin1Char('_'));
    return l.section(QLatin1Char('_'), 0, 0).toLower();
}

QString regionOf(const QString &locale)
{
    QString l = locale;
    l.replace(QLatin1Char('-'), QLatin1Char('_'));
    return l.section(QLatin1Char('_'), 1, 1).section(QLatin1Char('.'), 0, 0).toUpper();
}

int qualityRank(const QString &q)
{
    // Best for a phone first: medium sounds good and is fast enough.
    static const QStringList order{QStringLiteral("medium"),
                                   QStringLiteral("low"),
                                   QStringLiteral("high"),
                                   QStringLiteral("x_low")};
    const int i = order.indexOf(q);
    return i < 0 ? order.size() : i;
}

} // namespace

VoiceDownloader::VoiceDownloader(const QString &voiceDir,
                                 const QString &cacheDir,
                                 const QByteArray &userAgent,
                                 QObject *parent)
    : QObject(parent)
    , m_voiceDir(voiceDir)
    , m_cacheDir(cacheDir)
    , m_server(defaultServer())
    , m_language(QStringLiteral("en"))
    , m_userAgent(userAgent)
    , m_nam(new QNetworkAccessManager(this))
{
    QFile cached(m_cacheDir + QStringLiteral("/voices.json"));
    if (cached.open(QIODevice::ReadOnly))
        loadCatalogue(cached.readAll());
}

QString VoiceDownloader::defaultServer()
{
    return QStringLiteral("https://huggingface.co/rhasspy/piper-voices/resolve/main");
}

void VoiceDownloader::setServer(const QString &server)
{
    QString s = server.trimmed();
    while (s.endsWith(QLatin1Char('/')))
        s.chop(1);
    if (s.isEmpty())
        s = defaultServer();
    if (s == m_server)
        return;
    m_server = s;
    emit serverChanged();
}

void VoiceDownloader::setLanguage(const QString &language)
{
    if (language == m_language)
        return;
    m_language = language;
    emit languageChanged();
    emit voicesChanged();
}

bool VoiceDownloader::loadCatalogue(const QByteArray &json)
{
    const QJsonDocument doc = QJsonDocument::fromJson(json);
    if (!doc.isObject() || doc.object().isEmpty())
        return false;
    m_catalogue = doc.object();
    emit voicesChanged();
    return true;
}

QVariantList VoiceDownloader::voices() const
{
    const QString lang = languageOf(m_language);
    const QString region = regionOf(m_language);
    struct Row
    {
        QVariantMap map;
        bool sameRegion;
        int rank;
    };
    QList<Row> rows;
    for (auto it = m_catalogue.constBegin(); it != m_catalogue.constEnd(); ++it) {
        const QJsonObject v = it.value().toObject();
        const QJsonObject l = v.value(QStringLiteral("language")).toObject();
        if (l.value(QStringLiteral("family")).toString() != lang)
            continue;
        File model, config;
        if (!files(it.key(), &model, &config))
            continue;
        QVariantMap m;
        m.insert(QStringLiteral("key"), it.key());
        m.insert(QStringLiteral("name"), v.value(QStringLiteral("name")).toString());
        m.insert(QStringLiteral("quality"), v.value(QStringLiteral("quality")).toString());
        m.insert(QStringLiteral("region"), l.value(QStringLiteral("region")).toString());
        m.insert(QStringLiteral("country"), l.value(QStringLiteral("country_english")).toString());
        m.insert(QStringLiteral("speakers"), v.value(QStringLiteral("num_speakers")).toInt(1));
        m.insert(QStringLiteral("size"), model.size + config.size);
        m.insert(QStringLiteral("installed"),
                 QFileInfo::exists(m_voiceDir + QLatin1Char('/') + it.key()
                                   + QStringLiteral(".onnx")));
        rows.append(Row{m,
                        l.value(QStringLiteral("region")).toString() == region,
                        qualityRank(m.value(QStringLiteral("quality")).toString())});
    }
    std::stable_sort(rows.begin(), rows.end(), [](const Row &a, const Row &b) {
        if (a.sameRegion != b.sameRegion)
            return a.sameRegion;
        const QString an = a.map.value(QStringLiteral("name")).toString();
        const QString bn = b.map.value(QStringLiteral("name")).toString();
        if (an != bn)
            return an < bn;
        return a.rank < b.rank;
    });
    QVariantList out;
    for (const Row &r : rows)
        out.append(r.map);
    return out;
}

QStringList VoiceDownloader::installed() const
{
    QStringList keys;
    const QStringList models = QDir(m_voiceDir)
                                   .entryList({QStringLiteral("*.onnx")}, QDir::Files, QDir::Name);
    for (const QString &m : models) {
        if (QFileInfo::exists(m_voiceDir + QLatin1Char('/') + m + QStringLiteral(".json")))
            keys << m.left(m.size() - 5);
    }
    return keys;
}

QString VoiceDownloader::modelCardPath(const QString &voiceDir, const QString &key)
{
    return voiceDir + QLatin1Char('/') + key + QStringLiteral(".model-card.txt");
}

QString VoiceDownloader::modelCard(const QString &key) const
{
    if (key.isEmpty() || key.contains(QLatin1Char('/')))
        return QString();
    QFile f(modelCardPath(m_voiceDir, key));
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

bool VoiceDownloader::files(const QString &key, File *model, File *config, File *card) const
{
    const QJsonObject f = m_catalogue.value(key).toObject().value(QStringLiteral("files")).toObject();
    for (auto it = f.constBegin(); it != f.constEnd(); ++it) {
        File *dst = it.key().endsWith(QLatin1String(".onnx"))         ? model
                    : it.key().endsWith(QLatin1String(".onnx.json"))  ? config
                    : it.key().endsWith(QLatin1String("/MODEL_CARD")) ? card
                                                                      : nullptr;
        if (!dst)
            continue;
        const QJsonObject o = it.value().toObject();
        dst->path = it.key();
        dst->name = dst == card ? QFileInfo(modelCardPath(QString(), key)).fileName()
                                : QFileInfo(it.key()).fileName();
        dst->size = qint64(o.value(QStringLiteral("size_bytes")).toDouble());
        dst->md5 = o.value(QStringLiteral("md5_digest")).toString().toLatin1();
    }
    return !model->path.isEmpty() && !config->path.isEmpty();
}

void VoiceDownloader::refresh()
{
    if (m_catalogueReply)
        return;
    QNetworkRequest req{QUrl(m_server + QStringLiteral("/voices.json"))};
    req.setRawHeader("User-Agent", m_userAgent);
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    m_catalogueReply = m_nam->get(req);
    m_loading = true;
    m_error.clear();
    emit stateChanged();
    QNetworkReply *reply = m_catalogueReply;
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        m_loading = false;
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            m_error = tr("Cannot load the voice list: %1").arg(reply->errorString());
        } else if (!loadCatalogue(body)) {
            m_error = tr("The voice list is damaged");
        } else {
            QDir().mkpath(m_cacheDir);
            QSaveFile cache(m_cacheDir + QStringLiteral("/voices.json"));
            if (cache.open(QIODevice::WriteOnly)) {
                cache.write(body);
                cache.commit();
            }
        }
        emit stateChanged();
    });
}

void VoiceDownloader::download(const QString &key)
{
    if (!m_current.isEmpty())
        return; // one voice at a time
    File model, config, card;
    if (!files(key, &model, &config, &card)) {
        m_error = tr("Unknown voice %1").arg(key);
        emit stateChanged();
        emit failed(key, m_error);
        return;
    }
    QDir().mkpath(m_voiceDir);
    m_current = key;
    m_error.clear();
    m_pending = {model, config};
    m_total = model.size + config.size;
    if (!card.path.isEmpty()) {
        m_pending << card;
        m_total += card.size;
    }
    m_fetched.clear();
    m_done = 0;
    m_received = 0;
    emit stateChanged();
    emit progressChanged();
    startFile();
}

void VoiceDownloader::startFile()
{
    const File &f = m_pending.first();
    const QString part = m_voiceDir + QLatin1Char('/') + f.name + QStringLiteral(".download");
    m_out.setFileName(part);
    if (!m_out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        finish(tr("Cannot write %1").arg(part));
        return;
    }
    m_hash.reset();
    QNetworkRequest req{QUrl(m_server + QLatin1Char('/') + f.path)};
    req.setRawHeader("User-Agent", m_userAgent);
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    m_reply = m_nam->get(req);
    QNetworkReply *reply = m_reply;
    connect(reply, &QNetworkReply::readyRead, this, [this, reply]() {
        const QByteArray chunk = reply->readAll();
        m_hash.addData(chunk);
        m_out.write(chunk);
    });
    connect(reply, &QNetworkReply::downloadProgress, this, [this](qint64 received, qint64) {
        m_received = m_done + received;
        emit progressChanged();
    });
    connect(reply, &QNetworkReply::finished, this, &VoiceDownloader::onFileFinished);
}

void VoiceDownloader::onFileFinished()
{
    QNetworkReply *reply = m_reply;
    if (!reply)
        return;
    reply->deleteLater();
    m_reply = nullptr;
    const QByteArray rest = reply->readAll();
    m_hash.addData(rest);
    m_out.write(rest);
    m_out.close();
    const File f = m_pending.takeFirst();
    m_fetched << m_out.fileName();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (status == 404) {
        finish(tr("The voice server does not have this voice"));
        return;
    }
    if (reply->error() != QNetworkReply::NoError) {
        finish(reply->errorString());
        return;
    }
    if (QFileInfo(m_out.fileName()).size() != f.size || m_hash.result().toHex() != f.md5) {
        finish(tr("The downloaded voice is damaged"));
        return;
    }
    m_done += f.size;
    if (!m_pending.isEmpty()) {
        startFile();
        return;
    }
    // Model first: a model without its config is invisible to Speech. The
    // model card comes last.
    for (const QString &part : m_fetched) {
        const QString dest = part.left(part.size() - 9); // drop ".download"
        QFile::remove(dest);
        if (!QFile::rename(part, dest)) {
            finish(tr("Cannot write %1").arg(dest));
            return;
        }
    }
    QFile::remove(PiperVoice::tokensPath(m_voiceDir + QLatin1Char('/') + m_current
                                         + QStringLiteral(".onnx")));
    QString why;
    if (!PiperVoice::prepare(m_voiceDir + QLatin1Char('/') + m_current + QStringLiteral(".onnx"),
                             &why)) {
        finish(why);
        return;
    }
    finish(QString());
}

void VoiceDownloader::finish(const QString &message)
{
    const QString key = m_current;
    if (m_out.isOpen())
        m_out.close();
    if (!message.isEmpty()) {
        for (const QString &part : m_fetched)
            QFile::remove(part);
        QFile::remove(m_out.fileName());
    }
    m_current.clear();
    m_pending.clear();
    m_fetched.clear();
    m_error = message;
    emit stateChanged();
    if (message.isEmpty()) {
        emit voicesChanged();
        emit finished(key);
    } else {
        emit failed(key, message);
    }
}

void VoiceDownloader::cancel()
{
    if (m_current.isEmpty())
        return;
    if (m_reply) {
        QNetworkReply *r = m_reply;
        m_reply = nullptr;
        r->disconnect(this);
        r->abort();
        r->deleteLater();
    }
    if (m_out.isOpen())
        m_out.close();
    QFile::remove(m_out.fileName());
    for (const QString &part : m_fetched)
        QFile::remove(part);
    m_current.clear();
    m_pending.clear();
    m_fetched.clear();
    emit stateChanged();
}

bool VoiceDownloader::remove(const QString &key)
{
    if (key.isEmpty() || key.contains(QLatin1Char('/')) || key == m_current)
        return false;
    const QString model = m_voiceDir + QLatin1Char('/') + key + QStringLiteral(".onnx");
    QFile::remove(PiperVoice::tokensPath(model));
    QFile::remove(modelCardPath(m_voiceDir, key));
    QFile::remove(model + QStringLiteral(".json")); // config first: the voice disappears at once
    const bool ok = QFile::remove(model);
    emit voicesChanged();
    return ok;
}
