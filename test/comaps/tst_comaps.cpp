/*
 * CoMapsEngine against CoMaps' test map data/minsk-pass.mwm (a 2021 v10
 * extract around Minsk). Expected values are the ones the CLI of the spike
 * gave (docs/03-comaps-core-spike.md, section 4).
 *
 * Env: COMAPS_DIR (the prebuilt, its data/ is used) and SAILMAPS_TEST_MWM
 * (the .mwm to copy into a fresh maps directory). SAILMAPS_REAL_MWM may
 * name a current map from CoMaps' servers (CI uses Andorra.mwm) for the
 * realMap() test; without it that test is skipped.
 * SAILMAPS_COMAPS_FIXTURE=<dir> also writes the car route as JSON there
 * (test/comaps/fixture-route-car.js, used by tst_providers.qml).
 */
#include <QFile>
#include <QJsonDocument>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include "comapsengine.h"

static const QStringList kTypes = QStringList()
    << QStringLiteral("depart") << QStringLiteral("arrive") << QStringLiteral("waypoint")
    << QStringLiteral("continue") << QStringLiteral("slight-right") << QStringLiteral("right")
    << QStringLiteral("sharp-right") << QStringLiteral("uturn") << QStringLiteral("sharp-left")
    << QStringLiteral("left") << QStringLiteral("slight-left") << QStringLiteral("keep-right")
    << QStringLiteral("keep-left") << QStringLiteral("merge") << QStringLiteral("roundabout")
    << QStringLiteral("roundabout-exit") << QStringLiteral("ferry");

static QVariantMap ll(double lat, double lon)
{
    QVariantMap m;
    m.insert(QStringLiteral("lat"), lat);
    m.insert(QStringLiteral("lon"), lon);
    return m;
}

class TestCoMaps : public QObject
{
    Q_OBJECT
    QTemporaryDir m_dir;
    CoMapsEngine *m_engine = nullptr;

    // Runs a route and returns it, or the error text in *error.
    QVariantMap route(const QVariantList &wps, const QString &profile, QString *error = nullptr)
    {
        QSignalSpy ok(m_engine, &CoMapsEngine::routeFinished);
        QSignalSpy bad(m_engine, &CoMapsEngine::failed);
        QVariantMap opts;
        opts.insert(QStringLiteral("profile"), profile);
        opts.insert(QStringLiteral("lang"), QStringLiteral("en"));
        int id = m_engine->route(wps, opts);
        for (int i = 0; i < 300 && ok.isEmpty() && bad.isEmpty(); ++i) QTest::qWait(100);
        if (!bad.isEmpty()) {
            if (error) *error = bad.first().at(1).toString();
            return QVariantMap();
        }
        if (ok.isEmpty() || ok.first().at(0).toInt() != id) return QVariantMap();
        return ok.first().at(1).toMap();
    }

    QVariantList search(const QString &q, double lat = 0, double lon = 0)
    {
        QSignalSpy ok(m_engine, &CoMapsEngine::searchFinished);
        QVariantMap opts;
        if (lat) opts.insert(QStringLiteral("near"), ll(lat, lon));
        opts.insert(QStringLiteral("limit"), 10);
        opts.insert(QStringLiteral("lang"), QStringLiteral("en"));
        m_engine->search(q, opts);
        for (int i = 0; i < 300 && ok.isEmpty(); ++i) QTest::qWait(100);
        return ok.isEmpty() ? QVariantList() : ok.first().at(1).toList();
    }

    void checkContract(const QVariantMap &r)
    {
        const QVariantList pts = r.value(QStringLiteral("points")).toList();
        const QVariantList ms = r.value(QStringLiteral("maneuvers")).toList();
        QVERIFY(pts.size() >= 2);
        QVERIFY(ms.size() >= 2);
        QCOMPARE(ms.first().toMap().value(QStringLiteral("type")).toString(), QStringLiteral("depart"));
        QCOMPARE(ms.last().toMap().value(QStringLiteral("type")).toString(), QStringLiteral("arrive"));
        QCOMPARE(ms.last().toMap().value(QStringLiteral("index")).toInt(), pts.size() - 1);
        int last = 0;
        for (const QVariant &v : ms) {
            const QVariantMap m = v.toMap();
            QVERIFY2(kTypes.contains(m.value(QStringLiteral("type")).toString()),
                     qPrintable(m.value(QStringLiteral("type")).toString()));
            const int idx = m.value(QStringLiteral("index")).toInt();
            QVERIFY(idx >= last && idx < pts.size());
            last = idx;
        }
        const QVariantList t = r.value(QStringLiteral("timeAt")).toList();
        QCOMPARE(t.size(), pts.size());
        QVERIFY(qAbs(t.last().toDouble() - r.value(QStringLiteral("duration")).toDouble()) < 2);
    }

private slots:
    void initTestCase()
    {
        const QString prebuilt = QString::fromLocal8Bit(qgetenv("COMAPS_DIR"));
        const QString mwm = QString::fromLocal8Bit(qgetenv("SAILMAPS_TEST_MWM"));
        QVERIFY2(!prebuilt.isEmpty() && QFile::exists(mwm), "set COMAPS_DIR and SAILMAPS_TEST_MWM");
        QVERIFY(m_dir.isValid());
        const QString maps = m_dir.path() + QStringLiteral("/maps");
        QDir().mkpath(maps);
        QVERIFY(QFile::copy(mwm, maps + QStringLiteral("/minsk-pass.mwm")));
        const QString real = QString::fromLocal8Bit(qgetenv("SAILMAPS_REAL_MWM"));
        if (!real.isEmpty())
            QVERIFY(QFile::copy(real, maps + QLatin1Char('/') + QFileInfo(real).fileName()));
        m_engine = new CoMapsEngine(prebuilt + QStringLiteral("/data"), maps,
                                    m_dir.path() + QStringLiteral("/config"), this);
        QSignalSpy ready(m_engine, &CoMapsEngine::readyChanged);
        QVERIFY(ready.wait(30000));
        QVERIFY2(m_engine->ready(), qPrintable(m_engine->error()));
        // CoMaps kept its settings where it was told to, not in ~/.config/CoMaps.
        QVERIFY(QFileInfo(m_dir.path() + QStringLiteral("/config/CoMaps")).isDir());
    }

    void maps()
    {
        QVariantMap m;
        for (const QVariant &v : m_engine->maps())
            if (v.toMap().value(QStringLiteral("name")) == QStringLiteral("minsk-pass")) m = v.toMap();
        QCOMPARE(m.value(QStringLiteral("name")).toString(), QStringLiteral("minsk-pass"));
        QCOMPARE(m.value(QStringLiteral("version")).toLongLong(), 210811LL);
        QVERIFY(m.value(QStringLiteral("size")).toLongLong() > 500000);
        QVERIFY(m.value(QStringLiteral("south")).toDouble() < 53.9 && m.value(QStringLiteral("north")).toDouble() > 53.9);
    }

    void routeCar()
    {
        const QVariantMap r = route(QVariantList() << ll(53.8835, 27.5300) << ll(53.8960, 27.5700),
                                    QStringLiteral("car"));
        QVERIFY(!r.isEmpty());
        checkContract(r);
        // The spike's CLI: 4544 m, 455 s, 141 points, 12 steps.
        QVERIFY(qAbs(r.value(QStringLiteral("length")).toDouble() - 4544) < 5);
        QVERIFY(qAbs(r.value(QStringLiteral("duration")).toDouble() - 455) < 2);
        QCOMPARE(r.value(QStringLiteral("points")).toList().size(), 141);
        const QVariantList ms = r.value(QStringLiteral("maneuvers")).toList();
        QVERIFY2(ms.size() >= 8, qPrintable(QString::number(ms.size())));
        bool turn = false, text = false;
        for (const QVariant &v : ms) {
            const QVariantMap m = v.toMap();
            turn = turn || m.value(QStringLiteral("type")).toString().contains(QStringLiteral("right"))
                        || m.value(QStringLiteral("type")).toString().contains(QStringLiteral("left"));
            text = text || m.value(QStringLiteral("instruction")).toString().startsWith(QStringLiteral("Turn"));
        }
        QVERIFY(turn);
        QVERIFY(text);

        const QString fixture = QString::fromLocal8Bit(qgetenv("SAILMAPS_COMAPS_FIXTURE"));
        if (!fixture.isEmpty()) {
            // As a JS library, so QML tests can import it without file XHR.
            QFile f(fixture + QStringLiteral("/fixture-route-car.js"));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(".pragma library\n// Written by test/comaps/tst_comaps.cpp (SAILMAPS_COMAPS_FIXTURE): the real\n"
                    "// engine's car route on minsk-pass.mwm.\nvar ROUTE = ");
            f.write(QJsonDocument::fromVariant(r).toJson(QJsonDocument::Indented));
        }
    }

    void routeFootAndBicycle()
    {
        const QVariantList wps = QVariantList() << ll(53.8835, 27.5300) << ll(53.8960, 27.5700);
        const QVariantMap foot = route(wps, QStringLiteral("foot"));
        QVERIFY(!foot.isEmpty());
        checkContract(foot);
        // Spike: 3544 m, 2567 s.
        QVERIFY(qAbs(foot.value(QStringLiteral("length")).toDouble() - 3544) < 50);
        QVERIFY(foot.value(QStringLiteral("duration")).toDouble() > 2000);
        const QVariantMap bike = route(wps, QStringLiteral("bicycle"));
        QVERIFY(!bike.isEmpty());
        checkContract(bike);
    }

    void routeVia()
    {
        const QVariantMap r = route(QVariantList() << ll(53.8835, 27.5300) << ll(53.8900, 27.5500)
                                                   << ll(53.8960, 27.5700), QStringLiteral("car"));
        QVERIFY(!r.isEmpty());
        checkContract(r);
        bool via = false;
        for (const QVariant &v : r.value(QStringLiteral("maneuvers")).toList())
            via = via || v.toMap().value(QStringLiteral("type")).toString() == QStringLiteral("waypoint");
        QVERIFY(via);
    }

    void routeHeading()
    {
        QVariantMap start = ll(53.8835, 27.5300);
        start.insert(QStringLiteral("heading"), 90.0);
        const QVariantMap r = route(QVariantList() << start << ll(53.8960, 27.5700), QStringLiteral("car"));
        QVERIFY(!r.isEmpty());
        checkContract(r);
    }

    void routeOutsideMaps()
    {
        QString error;
        const QVariantMap r = route(QVariantList() << ll(60.17, 24.94) << ll(60.20, 24.95),
                                    QStringLiteral("car"), &error);
        QVERIFY(r.isEmpty());
        QCOMPARE(error, QStringLiteral("No offline map covers this place"));
    }

    void cancelRoute()
    {
        QSignalSpy ok(m_engine, &CoMapsEngine::routeFinished);
        QSignalSpy bad(m_engine, &CoMapsEngine::failed);
        QVariantMap opts;
        opts.insert(QStringLiteral("profile"), QStringLiteral("car"));
        int id = m_engine->route(QVariantList() << ll(53.8835, 27.5300) << ll(53.8960, 27.5700), opts);
        m_engine->cancel(id);
        QTest::qWait(2000);
        QCOMPARE(ok.size(), 0);
        QCOMPARE(bad.size(), 0);
        // and the engine still works afterwards
        QVERIFY(!route(QVariantList() << ll(53.8835, 27.5300) << ll(53.8960, 27.5700),
                       QStringLiteral("car")).isEmpty());
    }

    void searchAddress()
    {
        // Spike: two BSU buildings, "praspiekt Niezaliežnasci, 4".
        const QVariantList rs = search(QStringLiteral("Независимости 4"), 53.89, 27.55);
        QVERIFY2(rs.size() >= 1, qPrintable(QString::number(rs.size())));
        const QVariantMap p = rs.first().toMap();
        QVERIFY(!p.value(QStringLiteral("name")).toString().isEmpty());
        QVERIFY(qAbs(p.value(QStringLiteral("lat")).toDouble() - 53.89) < 0.1);
        QVERIFY(p.value(QStringLiteral("id")).toString().startsWith(QStringLiteral("comaps:minsk-pass:")));
    }

    void searchCategory()
    {
        const QVariantList rs = search(QStringLiteral("pharmacy"), 53.89, 27.55);
        QVERIFY(rs.size() >= 3);
        int pharmacies = 0;
        for (const QVariant &v : rs)
            if (v.toMap().value(QStringLiteral("category")).toString() == QStringLiteral("amenity/pharmacy")) ++pharmacies;
        QVERIFY2(pharmacies >= 3, qPrintable(rs.first().toMap().value(QStringLiteral("category")).toString()));
    }

    // A current map from CoMaps' servers (format and data of today, not the
    // 2021 test map): Andorra la Vella to Encamp.
    void realMap()
    {
        const QString real = QString::fromLocal8Bit(qgetenv("SAILMAPS_REAL_MWM"));
        if (real.isEmpty()) QSKIP("no SAILMAPS_REAL_MWM");
        const QString name = QFileInfo(real).completeBaseName();
        QVariantMap info;
        for (const QVariant &v : m_engine->maps())
            if (v.toMap().value(QStringLiteral("name")) == name) info = v.toMap();
        QVERIFY2(!info.isEmpty(), "the real map did not register (format too new or too old?)");
        qInfo("real map %s, version %lld", qPrintable(name), info.value(QStringLiteral("version")).toLongLong());
        const QStringList profiles = QStringList() << QStringLiteral("car") << QStringLiteral("foot");
        for (const QString &profile : profiles) {
            QString error;
            const QVariantMap r = route(QVariantList() << ll(42.5063, 1.5218) << ll(42.5352, 1.5833), profile, &error);
            QVERIFY2(!r.isEmpty(), qPrintable(profile + QStringLiteral(": ") + error));
            checkContract(r);
            const double len = r.value(QStringLiteral("length")).toDouble();
            qInfo("%s: %.0f m, %.0f s, %d maneuvers", qPrintable(profile), len,
                  r.value(QStringLiteral("duration")).toDouble(), r.value(QStringLiteral("maneuvers")).toList().size());
            QVERIFY2(len > 6000 && len < 16000, qPrintable(QString::number(len)));
        }
        const QVariantList rs = search(QStringLiteral("restaurant"), 42.507, 1.52);
        QVERIFY(rs.size() >= 3);
        QVERIFY(qAbs(rs.first().toMap().value(QStringLiteral("lat")).toDouble() - 42.5) < 0.2);
    }

    void reloadMaps()
    {
        QSignalSpy changed(m_engine, &CoMapsEngine::mapsChanged);
        QVERIFY(QFile::remove(m_engine->mapsDir() + QStringLiteral("/minsk-pass.mwm")));
        m_engine->reloadMaps();
        QVERIFY(changed.wait(10000));
        for (const QVariant &v : m_engine->maps())
            QVERIFY(v.toMap().value(QStringLiteral("name")) != QStringLiteral("minsk-pass"));
        QString error;
        route(QVariantList() << ll(53.8835, 27.5300) << ll(53.8960, 27.5700), QStringLiteral("car"), &error);
        QVERIFY2(error == QStringLiteral("No offline maps installed")
                 || error == QStringLiteral("No offline map covers this place"), qPrintable(error));
    }
};

QTEST_GUILESS_MAIN(TestCoMaps)
#include "tst_comaps.moc"
