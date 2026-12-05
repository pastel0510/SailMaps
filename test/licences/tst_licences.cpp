/*
 * Licences: what the Licences page lists and shows, that it reads nothing
 * outside the app's directory, and that the licence files the builds rely on
 * are in the repository.
 */
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QTemporaryDir>
#include <QtTest>

#include "licences.h"

static void writeFile(const QString &path, const QByteArray &data)
{
    QDir().mkpath(QFileInfo(path).path());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(data);
}

static QByteArray readAll(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

class TestLicences : public QObject
{
    Q_OBJECT
    QTemporaryDir m_tmp;
    QString m_share;

    QVariantMap component(const Licences &l, const QString &name)
    {
        for (const QVariant &v : l.components()) {
            if (v.toMap().value(QStringLiteral("name")).toString() == name)
                return v.toMap();
        }
        return QVariantMap();
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_tmp.isValid());
        m_share = m_tmp.path() + QStringLiteral("/share");
        writeFile(m_share + QStringLiteral("/LICENSE"), "MIT License\n");
        writeFile(m_share + QStringLiteral("/licenses/components.tsv"),
                  "sherpa-onnx\tApache-2.0\tspeech engine\thttps://example.org/sherpa v1\n"
                  "espeak-ng\tGPL-3.0-or-later\tphonemes\thttps://example.org/espeak abc\n"
                  "short line\n");
        writeFile(m_share + QStringLiteral("/licenses/sherpa-onnx-LICENSE.txt"), "Apache\n");
        writeFile(m_share + QStringLiteral("/licenses/espeak-ng-COPYING.txt"), "GPL\n");
        writeFile(m_share + QStringLiteral("/licenses/espeak-ng-COPYING.BSD2.txt"), "BSD\n");
        writeFile(m_share + QStringLiteral("/comaps/copyright.html"),
                  "<html><body><h1>Libraries</h1><p>ICU &amp; FreeType</p></body></html>");
        writeFile(m_tmp.path() + QStringLiteral("/secret.txt"), "secret\n");
    }

    void components()
    {
        Licences l(m_share);
        const QVariantList all = l.components();
        QVERIFY(all.size() >= 3);
        QCOMPARE(all.first().toMap().value(QStringLiteral("name")).toString(), QStringLiteral("SailMaps"));
        QCOMPARE(all.first().toMap().value(QStringLiteral("licence")).toString(), QStringLiteral("MIT"));

        const QVariantMap espeak = component(l, QStringLiteral("espeak-ng"));
        QCOMPARE(espeak.value(QStringLiteral("licence")).toString(), QStringLiteral("GPL-3.0-or-later"));
        QCOMPARE(espeak.value(QStringLiteral("source")).toString(), QStringLiteral("https://example.org/espeak abc"));
        QCOMPARE(espeak.value(QStringLiteral("files")).toList().size(), 2);
        const QVariantMap sherpa = component(l, QStringLiteral("sherpa-onnx"));
        QCOMPARE(sherpa.value(QStringLiteral("files")).toList().size(), 1);
        QVERIFY(component(l, QStringLiteral("short line")).isEmpty());
        QVERIFY(l.copyleft());
    }

    void noVoices()
    {
        // The plain build: SailMaps only, and no GPL text.
        QTemporaryDir plain;
        writeFile(plain.path() + QStringLiteral("/LICENSE"), "MIT License\n");
        Licences l(plain.path());
        QVERIFY(!l.copyleft());
        QVERIFY(component(l, QStringLiteral("espeak-ng")).isEmpty());
        QCOMPARE(l.text(QStringLiteral("LICENSE")), QStringLiteral("MIT License\n"));
    }

    void text()
    {
        Licences l(m_share);
        QCOMPARE(l.text(QStringLiteral("licenses/espeak-ng-COPYING.txt")), QStringLiteral("GPL\n"));
        const QString html = l.text(QStringLiteral("comaps/copyright.html"));
        QVERIFY(html.contains(QStringLiteral("ICU & FreeType")));
        QVERIFY(!html.contains(QLatin1Char('<')));
        // Nothing outside the app's directory, however it is asked for.
        QVERIFY(l.text(QStringLiteral("../secret.txt")).isEmpty());
        QVERIFY(l.text(QStringLiteral("licenses/../../secret.txt")).isEmpty());
        QVERIFY(l.text(m_tmp.path() + QStringLiteral("/secret.txt")).isEmpty());
        QVERIFY(l.text(QStringLiteral("no-such-file")).isEmpty());
        QVERIFY(l.text(QString()).isEmpty());
        QVERIFY(QFile::link(m_tmp.path() + QStringLiteral("/secret.txt"), m_share + QStringLiteral("/link.txt")));
        QVERIFY(l.text(QStringLiteral("link.txt")).isEmpty());
    }

    void repositoryFiles()
    {
        // The root LICENSE is what GitHub shows; the app installs its own copy.
        const QByteArray root = readAll(QStringLiteral(ROOT_DIR "/LICENSE"));
        QVERIFY(root.startsWith("MIT License"));
        QCOMPARE(readAll(QStringLiteral(ROOT_DIR "/harbour-sailmaps/LICENSE")), root);

        // Every voices component names its licence, source and licence files,
        // and sherpa-onnx's tag is the version fetch-sherpa.sh downloads.
        const QString version = QString::fromUtf8(readAll(QStringLiteral(ROOT_DIR "/tools/voices/SHERPA_VERSION"))).trimmed();
        const QStringList lines = QString::fromUtf8(readAll(QStringLiteral(ROOT_DIR "/tools/voices/components.txt")))
                .split(QLatin1Char('\n'));
        int n = 0;
        bool sherpa = false, espeak = false;
        for (QString line : lines) {
            line = line.trimmed();
            if (line.isEmpty() || line.startsWith(QLatin1Char('#')))
                continue;
            QStringList f = line.split(QLatin1Char('|'));
            for (QString &s : f)
                s = s.trimmed();
            QCOMPARE(f.size(), 6);
            for (const QString &s : f)
                QVERIFY2(!s.isEmpty(), qPrintable(line));
            QVERIFY2(f.at(2).startsWith(QLatin1String("https://")), qPrintable(line));
            ++n;
            if (f.at(0) == QLatin1String("sherpa-onnx")) {
                sherpa = true;
                QCOMPARE(f.at(3), QStringLiteral("refs/tags/v") + version);
            }
            if (f.at(0) == QLatin1String("espeak-ng")) {
                espeak = true;
                QVERIFY(f.at(1).startsWith(QLatin1String("GPL-3.0")));
            }
        }
        QVERIFY(n >= 10);
        QVERIFY(sherpa && espeak);
    }
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);   // QTextDocument
    TestLicences t;
    return QTest::qExec(&t, argc, argv);
}

#include "tst_licences.moc"
