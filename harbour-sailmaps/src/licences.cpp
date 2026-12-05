#include "licences.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStringList>
#include <QTextDocument>

Licences::Licences(const QString &shareDir, QObject *parent)
    : QObject(parent)
    , m_share(QDir(shareDir).absolutePath())
{
    add(QStringLiteral("SailMaps"),
        QStringLiteral("MIT"),
        tr("this app"),
        QStringLiteral("https://github.com/pastel0510/SailMaps"),
        {QStringLiteral("LICENSE")});

#ifdef SAILMAPS_COMAPS
    add(QStringLiteral("CoMaps"),
        QStringLiteral("Apache-2.0"),
        tr("offline search and routing"),
        QStringLiteral("https://github.com/comaps/comaps " SAILMAPS_COMAPS_COMMIT),
        {QStringLiteral("comaps/COMAPS-LICENSE"), QStringLiteral("comaps/COMAPS-NOTICE")});
    add(tr("Libraries in the CoMaps core"),
        tr("various (ICU, HarfBuzz, FreeType, protobuf, …)"),
        tr("compiled into the app with CoMaps"),
        QString(),
        {QStringLiteral("comaps/copyright.html"),
         QStringLiteral("comaps/ICU-LICENSE"),
         QStringLiteral("comaps/HARFBUZZ-COPYING"),
         QStringLiteral("comaps/MINIZIP-LICENSE")});
#endif

    // The voices build: one line per component (tools/voices/components.txt);
    // its licence files are named <component>-<file>.
    QFile tsv(m_share + QStringLiteral("/licenses/components.tsv"));
    if (tsv.open(QIODevice::ReadOnly)) {
        const QStringList files = QDir(m_share + QStringLiteral("/licenses"))
                                      .entryList(QDir::Files, QDir::Name);
        while (!tsv.atEnd()) {
            const QStringList f
                = QString::fromUtf8(tsv.readLine()).trimmed().split(QLatin1Char('\t'));
            if (f.size() < 4)
                continue;
            QStringList mine;
            for (const QString &file : files) {
                if (file.startsWith(f.at(0) + QLatin1Char('-')))
                    mine << QStringLiteral("licenses/") + file;
            }
            add(f.at(0), f.at(1), f.at(2), f.at(3), mine);
            if (f.at(1).startsWith(QLatin1String("GPL"))
                || f.at(1).startsWith(QLatin1String("LGPL")))
                m_copyleft = true;
        }
    }
}

void Licences::add(const QString &name,
                   const QString &licence,
                   const QString &role,
                   const QString &source,
                   const QStringList &files)
{
    QVariantList list;
    for (const QString &f : files) {
        if (!QFileInfo(m_share + QLatin1Char('/') + f).isFile())
            continue;
        QVariantMap m;
        m.insert(QStringLiteral("title"), QFileInfo(f).fileName());
        m.insert(QStringLiteral("path"), f);
        list << m;
    }
    QVariantMap c;
    c.insert(QStringLiteral("name"), name);
    c.insert(QStringLiteral("licence"), licence);
    c.insert(QStringLiteral("role"), role);
    c.insert(QStringLiteral("source"), source);
    c.insert(QStringLiteral("files"), list);
    m_components << c;
}

QString Licences::text(const QString &path) const
{
    const QString full = QFileInfo(m_share + QLatin1Char('/') + path).canonicalFilePath();
    const QString root = QFileInfo(m_share).canonicalFilePath();
    if (full.isEmpty() || root.isEmpty() || !full.startsWith(root + QLatin1Char('/')))
        return QString();
    QFile f(full);
    if (!f.open(QIODevice::ReadOnly))
        return QString();
    const QString body = QString::fromUtf8(f.readAll());
    if (full.endsWith(QLatin1String(".html"))) {
        QTextDocument doc;
        doc.setHtml(body);
        return doc.toPlainText();
    }
    return body;
}
