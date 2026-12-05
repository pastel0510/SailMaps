/*
 * MapDownloader: catalogue from countries.txt, the CoMaps URL scheme,
 * checksum and size checks, falling back to the next mirror, queueing,
 * cancel and delete. A python3 http.server serves the "mirror".
 */
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtTest>

#include "mapdownloader.h"

class TestMapDownloader : public QObject
{
    Q_OBJECT
    QTemporaryDir m_tmp;
    QProcess m_server;
    QString m_data, m_maps, m_www;
    QByteArray m_good;
    int m_port = 0;

    void writeFile(const QString &path, const QByteArray &data)
    {
        QDir().mkpath(QFileInfo(path).path());
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(data);
    }

    MapDownloader *make()
    {
        MapDownloader *d = new MapDownloader(m_data, m_maps, QStringLiteral("fi"), "test-agent", this);
        // First a mirror that is down, then the working one.
        d->setServers(QStringList() << QStringLiteral("http://127.0.0.1:1/")
                                    << QStringLiteral("http://127.0.0.1:%1").arg(m_port));
        return d;
    }

private slots:
    void initTestCase()
    {
        QVERIFY(m_tmp.isValid());
        m_data = m_tmp.path() + QStringLiteral("/data");
        m_maps = m_tmp.path() + QStringLiteral("/maps");
        m_www = m_tmp.path() + QStringLiteral("/www");
        m_good = QByteArray(300000, 'm');
        const QByteArray sha = QCryptographicHash::hash(m_good, QCryptographicHash::Sha1).toBase64();
        writeFile(m_data + QStringLiteral("/countries.txt"), QByteArray(
            "{\"id\":\"Countries\",\"v\":261105,\"map_series\":\"2026.10.27\",\"g\":["
            "{\"id\":\"Andorra\",\"s\":300000,\"sha1_base64\":\"") + sha + "\"},"
            "{\"id\":\"Finland\",\"g\":["
            "{\"id\":\"Finland_Southern Finland_Helsinki\",\"s\":300000,\"sha1_base64\":\"" + sha + "\"},"
            "{\"id\":\"Finland_Broken\",\"s\":300000,\"sha1_base64\":\"" + sha + "\"}]}]}");
        writeFile(m_data + QStringLiteral("/countries-strings/en.json/localize.json"),
                  "{\"Finland\":\"Finland\",\"Finland_Southern Finland_Helsinki\":\"Southern Finland - Helsinki\"}");
        writeFile(m_data + QStringLiteral("/countries-strings/fi.json/localize.json"), "{\"Finland\":\"Suomi\"}");
        const QString dir = m_www + QStringLiteral("/maps/2026.10.27/261105/");
        writeFile(dir + QStringLiteral("Andorra.mwm"), m_good);
        writeFile(dir + QStringLiteral("Finland_Southern Finland_Helsinki.mwm"), m_good);
        QByteArray bad = m_good;
        bad[1000] = 'x';
        writeFile(dir + QStringLiteral("Finland_Broken.mwm"), bad);

        // A free port, then the server on it.
        QTcpServer probe;
        QVERIFY(probe.listen(QHostAddress::LocalHost));
        m_port = probe.serverPort();
        probe.close();
        m_server.setWorkingDirectory(m_www);
        m_server.start(QStringLiteral("python3"), QStringList() << QStringLiteral("-m") << QStringLiteral("http.server")
                       << QString::number(m_port) << QStringLiteral("--bind") << QStringLiteral("127.0.0.1"));
        QVERIFY(m_server.waitForStarted());
        for (int i = 0; i < 50; ++i) {
            QTcpSocket s;
            s.connectToHost(QHostAddress::LocalHost, quint16(m_port));
            if (s.waitForConnected(100)) break;
            QTest::qWait(100);
        }
    }

    void cleanupTestCase()
    {
        m_server.kill();
        m_server.waitForFinished();
    }

    void catalogue()
    {
        MapDownloader *d = make();
        QCOMPARE(d->dataVersion(), 261105LL);
        QCOMPARE(d->mapSeries(), QStringLiteral("2026.10.27"));
        QCOMPARE(d->catalogue().size(), 3);
        // Grouped by the country, named in the UI language, else English.
        QVariantMap hel;
        for (const QVariant &v : d->catalogue())
            if (v.toMap().value(QStringLiteral("id")) == QStringLiteral("Finland_Southern Finland_Helsinki")) hel = v.toMap();
        QCOMPARE(hel.value(QStringLiteral("group")).toString(), QStringLiteral("Suomi"));
        QCOMPARE(hel.value(QStringLiteral("name")).toString(), QStringLiteral("Southern Finland - Helsinki"));
        QCOMPARE(d->nameOf(QStringLiteral("Andorra")), QStringLiteral("Andorra"));
        QCOMPARE(d->urlFor(QStringLiteral("Finland_Southern Finland_Helsinki"), 1),
                 QStringLiteral("http://127.0.0.1:%1/maps/2026.10.27/261105/Finland_Southern%20Finland_Helsinki.mwm").arg(m_port));
        d->setServers(QStringList());
        QCOMPARE(d->servers(), MapDownloader::defaultServers());
        delete d;
    }

    void downloadWithFallbackAndQueue()
    {
        MapDownloader *d = make();
        QSignalSpy done(d, &MapDownloader::finished);
        QSignalSpy bad(d, &MapDownloader::failed);
        QSignalSpy changed(d, &MapDownloader::mapsChanged);
        d->download(QStringLiteral("Andorra"));
        d->download(QStringLiteral("Finland_Southern Finland_Helsinki"));
        d->download(QStringLiteral("Andorra"));   // already queued: ignored
        QCOMPARE(d->current(), QStringLiteral("Andorra"));
        QCOMPARE(d->queue(), QStringList() << QStringLiteral("Finland_Southern Finland_Helsinki"));
        QTRY_COMPARE_WITH_TIMEOUT(done.size(), 2, 20000);
        QCOMPARE(bad.size(), 0);
        QCOMPARE(changed.size(), 2);
        QFile f(m_maps + QStringLiteral("/Finland_Southern Finland_Helsinki.mwm"));
        QVERIFY(f.open(QIODevice::ReadOnly));
        QCOMPARE(f.readAll(), m_good);
        QVERIFY(!QFile::exists(m_maps + QStringLiteral("/Andorra.mwm.download")));
        QVERIFY(d->current().isEmpty());
        delete d;
    }

    void damagedMapIsRejected()
    {
        MapDownloader *d = make();
        QSignalSpy bad(d, &MapDownloader::failed);
        d->download(QStringLiteral("Finland_Broken"));
        QTRY_COMPARE_WITH_TIMEOUT(bad.size(), 1, 20000);
        QCOMPARE(bad.first().at(1).toString(), QStringLiteral("The downloaded map is damaged"));
        QVERIFY(!QFile::exists(m_maps + QStringLiteral("/Finland_Broken.mwm")));
        QVERIFY(!QFile::exists(m_maps + QStringLiteral("/Finland_Broken.mwm.download")));
        delete d;
    }

    void missingEverywhere()
    {
        MapDownloader *d = make();
        QSignalSpy bad(d, &MapDownloader::failed);
        QFile::remove(m_www + QStringLiteral("/maps/2026.10.27/261105/Andorra.mwm"));
        d->download(QStringLiteral("Andorra"));
        QTRY_COMPARE_WITH_TIMEOUT(bad.size(), 1, 20000);
        QCOMPARE(bad.first().at(1).toString(), QStringLiteral("The map server does not have this map"));
        // The installed copy from before is untouched.
        QVERIFY(QFile::exists(m_maps + QStringLiteral("/Andorra.mwm")));
        delete d;
    }

    void cancelAndRemove()
    {
        MapDownloader *d = make();
        QSignalSpy done(d, &MapDownloader::finished);
        d->download(QStringLiteral("Finland_Southern Finland_Helsinki"));
        d->cancel(QStringLiteral("Finland_Southern Finland_Helsinki"));
        QVERIFY(d->current().isEmpty());
        QTest::qWait(500);
        QCOMPARE(done.size(), 0);
        QSignalSpy changed(d, &MapDownloader::mapsChanged);
        QVERIFY(d->remove(QStringLiteral("Andorra")));
        QCOMPARE(changed.size(), 1);
        QVERIFY(!QFile::exists(m_maps + QStringLiteral("/Andorra.mwm")));
        QVERIFY(!d->remove(QStringLiteral("Andorra")));
        delete d;
    }
};

QTEST_GUILESS_MAIN(TestMapDownloader)
#include "tst_mapdownloader.moc"
