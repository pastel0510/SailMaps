/*
 * Piper voices: PiperVoice::prepare on a tiny model with Piper's signature
 * (fixtures/, made by make-fake-piper.py), VoiceDownloader against a python3
 * http.server, and, when built with SHERPA_DIR, the built-in engine
 * speaking through Speech with that model and with a real voice.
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

#include "speech.h"
#include "voices/pipervoice.h"
#include "voices/voicedownloader.h"

static const char kFake[] = "fi_FI-fake-low";

class TestVoices : public QObject
{
    Q_OBJECT
    QTemporaryDir m_tmp;
    QProcess m_server;
    QString m_www;
    int m_port = 0;

    static QByteArray readAll(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }
    static void writeFile(const QString &path, const QByteArray &data)
    {
        QDir().mkpath(QFileInfo(path).path());
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(data);
    }
    // A fresh copy of the fixture voice in its own directory.
    QString fakeVoice()
    {
        static int n = 0;
        const QString dir = m_tmp.path() + QStringLiteral("/copy%1").arg(++n);
        QDir().mkpath(dir);
        const QString onnx = dir + QLatin1Char('/') + QLatin1String(kFake) + QStringLiteral(".onnx");
        QFile::copy(QStringLiteral(FIXTURES "/") + QLatin1String(kFake) + QStringLiteral(".onnx"), onnx);
        QFile::copy(QStringLiteral(FIXTURES "/") + QLatin1String(kFake) + QStringLiteral(".onnx.json"), onnx + QStringLiteral(".json"));
        QFile(onnx).setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        return onnx;
    }
    VoiceDownloader *make(const QString &voiceDir)
    {
        VoiceDownloader *d = new VoiceDownloader(voiceDir, m_tmp.path() + QStringLiteral("/cache"), "test-agent", this);
        d->setServer(QStringLiteral("http://127.0.0.1:%1/").arg(m_port));
        d->setLanguage(QStringLiteral("fi_FI"));
        return d;
    }
    static QString fileEntry(const QString &path, const QByteArray &data)
    {
        return QStringLiteral("\"%1\":{\"size_bytes\":%2,\"md5_digest\":\"%3\"}")
            .arg(path).arg(data.size())
            .arg(QString::fromLatin1(QCryptographicHash::hash(data, QCryptographicHash::Md5).toHex()));
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_tmp.isValid());
        QStandardPaths::setTestModeEnabled(true);
        m_www = m_tmp.path() + QStringLiteral("/www");
        const QByteArray model = readAll(QStringLiteral(FIXTURES "/") + QLatin1String(kFake) + QStringLiteral(".onnx"));
        const QByteArray config = readAll(QStringLiteral(FIXTURES "/") + QLatin1String(kFake) + QStringLiteral(".onnx.json"));
        QVERIFY(!model.isEmpty() && !config.isEmpty());

        // Piper's catalogue layout: <family>/<code>/<name>/<quality>/<key>.onnx
        QStringList entries;
        const QByteArray card = "# Model card for fake\n\n* License: CC0\n";
        auto voice = [&](const QString &family, const QString &code, const QString &name, const QString &quality,
                         bool serve, const QByteArray &served) {
            const QString key = code + QLatin1Char('-') + name + QLatin1Char('-') + quality;
            const QString base = family + QLatin1Char('/') + code + QLatin1Char('/') + name + QLatin1Char('/') + quality + QLatin1Char('/') + key;
            if (serve) {
                writeFile(m_www + QLatin1Char('/') + base + QStringLiteral(".onnx"), served);
                writeFile(m_www + QLatin1Char('/') + base + QStringLiteral(".onnx.json"), config);
                writeFile(m_www + QLatin1Char('/') + QFileInfo(base).path() + QStringLiteral("/MODEL_CARD"), card);
            }
            entries << QStringLiteral("\"%1\":{\"key\":\"%1\",\"name\":\"%2\",\"quality\":\"%3\",\"num_speakers\":1,"
                                      "\"language\":{\"code\":\"%4\",\"family\":\"%5\",\"region\":\"%6\",\"country_english\":\"C%6\"},"
                                      "\"files\":{%7,%8,%9}}")
                           .arg(key, name, quality, code, family, code.section(QLatin1Char('_'), 1))
                           .arg(fileEntry(base + QStringLiteral(".onnx"), model),
                                fileEntry(base + QStringLiteral(".onnx.json"), config),
                                fileEntry(QFileInfo(base).path() + QStringLiteral("/MODEL_CARD"), card));
        };
        QByteArray damaged = model;
        damaged[10] = char(damaged[10] ^ 0x55);
        voice(QStringLiteral("fi"), QStringLiteral("fi_FI"), QStringLiteral("fake"), QStringLiteral("low"), true, model);
        voice(QStringLiteral("fi"), QStringLiteral("fi_FI"), QStringLiteral("fake"), QStringLiteral("medium"), true, model);
        voice(QStringLiteral("fi"), QStringLiteral("fi_FI"), QStringLiteral("broken"), QStringLiteral("low"), true, damaged);
        voice(QStringLiteral("fi"), QStringLiteral("fi_FI"), QStringLiteral("missing"), QStringLiteral("low"), false, model);
        voice(QStringLiteral("fi"), QStringLiteral("fi_XX"), QStringLiteral("aaa"), QStringLiteral("low"), true, model);
        voice(QStringLiteral("en"), QStringLiteral("en_GB"), QStringLiteral("alan"), QStringLiteral("low"), true, model);
        writeFile(m_www + QStringLiteral("/voices.json"), QStringLiteral("{%1}").arg(entries.join(QLatin1Char(','))).toUtf8());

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

    void prepare()
    {
        const QString onnx = fakeVoice();
        QString err;
        QVERIFY(PiperVoice::metadata(onnx, &err).isEmpty());
        QVERIFY2(err.isEmpty(), qPrintable(err));   // a valid model without metadata
        QVERIFY(!PiperVoice::isPrepared(onnx));

        QVERIFY2(PiperVoice::prepare(onnx, &err), qPrintable(err));
        QVERIFY(PiperVoice::isPrepared(onnx));
        const QMap<QString, QString> m = PiperVoice::metadata(onnx, &err);
        QVERIFY2(err.isEmpty(), qPrintable(err));
        QCOMPARE(m.value(QStringLiteral("comment")), QStringLiteral("piper"));
        QCOMPARE(m.value(QStringLiteral("model_type")), QStringLiteral("vits"));
        QCOMPARE(m.value(QStringLiteral("language")), QStringLiteral("Finnish"));
        QCOMPARE(m.value(QStringLiteral("voice")), QStringLiteral("fi"));
        QCOMPARE(m.value(QStringLiteral("sample_rate")), QStringLiteral("16000"));
        QCOMPARE(m.value(QStringLiteral("n_speakers")), QStringLiteral("1"));
        QCOMPARE(m.value(QStringLiteral("has_espeak")), QStringLiteral("1"));

        // tokens: "<symbol> <id>", one per phoneme_id_map entry.
        QStringList tokens = QString::fromUtf8(readAll(PiperVoice::tokensPath(onnx))).split(QLatin1Char('\n'));
        tokens.removeAll(QString());
        QVERIFY(tokens.contains(QStringLiteral("_ 0")));
        QVERIFY(tokens.contains(QStringLiteral("  3")));        // the space symbol
        QVERIFY(tokens.contains(QStringLiteral("ə 36")));
        QCOMPARE(tokens.size(), 49);

        // Idempotent: nothing appended twice.
        const qint64 size = QFileInfo(onnx).size();
        QVERIFY(PiperVoice::prepare(onnx, &err));
        QCOMPARE(QFileInfo(onnx).size(), size);
    }

    void sherpaConfigValues()
    {
        // Values as sherpa-onnx's add_meta_data.py derives them.
        const QString json = m_tmp.path() + QStringLiteral("/cfg.onnx.json");
        writeFile(json, "{\"audio\":{\"sample_rate\":22500},\"espeak\":{\"voice\":\"pt-PT\"},"
                        "\"language\":{\"code\":\"pt_PT\"},\"num_speakers\":4,\"phoneme_id_map\":{\"a\":[5]}}");
        QMap<QString, QString> m = PiperVoice::sherpaMetadata(json);
        QCOMPARE(m.value(QStringLiteral("sample_rate")), QStringLiteral("22050"));
        QCOMPARE(m.value(QStringLiteral("voice")), QStringLiteral("pt"));
        QCOMPARE(m.value(QStringLiteral("language")), QStringLiteral("Portuguese"));
        QCOMPARE(m.value(QStringLiteral("n_speakers")), QStringLiteral("4"));

        writeFile(json, "{\"audio\":{\"sample_rate\":22050},\"espeak\":{\"voice\":\"cmn\"},\"phoneme_type\":\"pinyin\"}");
        QString err;
        QVERIFY(PiperVoice::sherpaMetadata(json, &err).isEmpty());
        QVERIFY(!err.isEmpty());
    }

    void notAModel()
    {
        const QString bad = m_tmp.path() + QStringLiteral("/bad.onnx");
        writeFile(bad, QByteArray("\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff\xff", 12));
        writeFile(bad + QStringLiteral(".json"), "{\"audio\":{\"sample_rate\":16000},\"espeak\":{\"voice\":\"fi\"},\"phoneme_id_map\":{\"a\":[5]}}");
        QString err;
        QVERIFY(PiperVoice::metadata(bad, &err).isEmpty());
        QVERIFY(!err.isEmpty());
        QVERIFY(!PiperVoice::prepare(bad, &err));
        QCOMPARE(QFileInfo(bad).size(), 12LL);   // left alone

        // A truncated model (a download cut short) is refused too.
        const QString cut = fakeVoice();
        QFile f(cut);
        QVERIFY(f.resize(QFileInfo(cut).size() - 20));
        QVERIFY(!PiperVoice::prepare(cut, &err));
    }

    void catalogue()
    {
        const QString dir = m_tmp.path() + QStringLiteral("/voices-cat");
        VoiceDownloader *d = make(dir);
        QVERIFY(!d->hasCatalogue());
        QSignalSpy changed(d, &VoiceDownloader::voicesChanged);
        d->refresh();
        QVERIFY(d->loading());
        QTRY_VERIFY(!d->loading());
        QVERIFY2(d->error().isEmpty(), qPrintable(d->error()));
        QVERIFY(changed.count() >= 1);
        QStringList keys;
        for (const QVariant &v : d->voices())
            keys << v.toMap().value(QStringLiteral("key")).toString();
        // Finnish only; Finland's region first, by name, medium before low.
        QCOMPARE(keys, QStringList() << QStringLiteral("fi_FI-broken-low") << QStringLiteral("fi_FI-fake-medium")
                                     << QStringLiteral("fi_FI-fake-low") << QStringLiteral("fi_FI-missing-low")
                                     << QStringLiteral("fi_XX-aaa-low"));
        const QVariantMap first = d->voices().first().toMap();
        QCOMPARE(first.value(QStringLiteral("country")).toString(), QStringLiteral("CFI"));
        QVERIFY(first.value(QStringLiteral("size")).toLongLong() > 200);
        QCOMPARE(first.value(QStringLiteral("installed")).toBool(), false);
        d->setLanguage(QStringLiteral("en-GB"));
        QCOMPARE(d->voices().size(), 1);

        // The catalogue is cached for the next start.
        VoiceDownloader *again = new VoiceDownloader(dir, m_tmp.path() + QStringLiteral("/cache"), "x", this);
        QVERIFY(again->hasCatalogue());
    }

    void downloadAndRemove()
    {
        const QString dir = m_tmp.path() + QStringLiteral("/voices-dl");
        VoiceDownloader *d = make(dir);
        d->refresh();
        QTRY_VERIFY(d->hasCatalogue() && !d->loading());
        QSignalSpy done(d, &VoiceDownloader::finished);
        QSignalSpy changed(d, &VoiceDownloader::voicesChanged);
        d->download(QStringLiteral("fi_FI-fake-low"));
        QCOMPARE(d->current(), QStringLiteral("fi_FI-fake-low"));
        QTRY_COMPARE(done.count(), 1);
        QVERIFY2(d->error().isEmpty(), qPrintable(d->error()));
        QVERIFY(d->current().isEmpty());
        QCOMPARE(d->received(), d->total());
        QVERIFY(changed.count() >= 1);
        const QString onnx = dir + QStringLiteral("/fi_FI-fake-low.onnx");
        QVERIFY(QFileInfo::exists(onnx + QStringLiteral(".json")));
        QVERIFY(PiperVoice::isPrepared(onnx));   // ready for the built-in engine
        QCOMPARE(d->installed(), QStringList() << QStringLiteral("fi_FI-fake-low"));
        QCOMPARE(QDir(dir).entryList({ QStringLiteral("*.download") }, QDir::Files).size(), 0);
        // Its model card (licence and credits) comes with it.
        QVERIFY(d->modelCard(QStringLiteral("fi_FI-fake-low")).contains(QStringLiteral("License: CC0")));
        QVERIFY(d->modelCard(QStringLiteral("../fi_FI-fake-low")).isEmpty());
        QVERIFY(d->modelCard(QStringLiteral("fi_FI-fake-medium")).isEmpty());
        // Speech finds it (as Piper's input, whichever engine runs it).
        QCOMPARE(Speech::piperModelFor(QStringLiteral("fi_FI"), { dir }), onnx);

        QVERIFY(d->remove(QStringLiteral("fi_FI-fake-low")));
        QVERIFY(d->installed().isEmpty());
        QVERIFY(!QFileInfo::exists(PiperVoice::tokensPath(onnx)));
        QVERIFY(d->modelCard(QStringLiteral("fi_FI-fake-low")).isEmpty());
        QCOMPARE(QDir(dir).entryList(QDir::Files).size(), 0);
        QVERIFY(!d->remove(QStringLiteral("../escape")));
    }

    void damagedAndMissing()
    {
        const QString dir = m_tmp.path() + QStringLiteral("/voices-bad");
        VoiceDownloader *d = make(dir);
        d->refresh();
        QTRY_VERIFY(d->hasCatalogue() && !d->loading());
        QSignalSpy failed(d, &VoiceDownloader::failed);
        d->download(QStringLiteral("fi_FI-broken-low"));
        QTRY_COMPARE(failed.count(), 1);
        QCOMPARE(failed.at(0).at(1).toString(), QStringLiteral("The downloaded voice is damaged"));
        d->download(QStringLiteral("fi_FI-missing-low"));
        QTRY_COMPARE(failed.count(), 2);
        QCOMPARE(failed.at(1).at(1).toString(), QStringLiteral("The voice server does not have this voice"));
        d->download(QStringLiteral("no-such-voice"));
        QCOMPARE(failed.count(), 3);
        QVERIFY(d->installed().isEmpty());
        QCOMPARE(QDir(dir).entryList(QDir::Files).size(), 0);   // nothing left behind
    }

    void cancel()
    {
        const QString dir = m_tmp.path() + QStringLiteral("/voices-cancel");
        VoiceDownloader *d = make(dir);
        d->refresh();
        QTRY_VERIFY(d->hasCatalogue() && !d->loading());
        QSignalSpy done(d, &VoiceDownloader::finished);
        d->download(QStringLiteral("fi_FI-fake-medium"));
        d->cancel();
        QVERIFY(d->current().isEmpty());
        QTest::qWait(300);
        QCOMPARE(done.count(), 0);
        QCOMPARE(QDir(dir).entryList(QDir::Files).size(), 0);
    }

#ifdef SAILMAPS_VOICES
    void builtInEngine()
    {
        const QString onnx = fakeVoice();
        Speech s(nullptr, { QFileInfo(onnx).path() }, { m_tmp.path() }, QStringLiteral(ESPEAK_DATA));
        s.setLanguage(QStringLiteral("fi-FI"));
        QVERIFY(s.piperVoices());
        QVERIFY(s.available());
        QCOMPARE(s.engine(), QStringLiteral("Piper (fi_FI-fake-low)"));
        QVERIFY(PiperVoice::isPrepared(onnx));   // prepared when chosen
        QSignalSpy wav(&s, &Speech::synthesized);
        QSignalSpy err(&s, &Speech::error);
        // The second prompt supersedes the first: only it is played.
        s.say(QStringLiteral("Käänny vasemmalle."));
        s.say(QStringLiteral("Käänny oikealle 300 metrin päästä."));
        QTRY_COMPARE_WITH_TIMEOUT(wav.count(), 1, 20000);
        QTest::qWait(300);
        QCOMPARE(wav.count(), 1);
        QVERIFY2(err.isEmpty(), err.isEmpty() ? "" : qPrintable(err.first().first().toString()));
        // The fake model returns one sample per phoneme id: espeak ran.
        QVERIFY(QFileInfo(wav.first().first().toString()).size() > 44 + 2 * 20);

        // No voice for the language: no engine (the Harbour case).
        s.setLanguage(QStringLiteral("sv-SE"));
        QVERIFY(!s.available());
    }

    void builtInRealVoice()
    {
        const QString src = QString::fromLocal8Bit(qgetenv("SAILMAPS_REAL_PIPER"));
        if (src.isEmpty())
            QSKIP("Set SAILMAPS_REAL_PIPER to a directory with a Piper voice (CI downloads one)");
        const QString model = Speech::piperModelFor(QStringLiteral("fi_FI"), { src });
        QVERIFY2(!model.isEmpty(), "no Finnish voice in SAILMAPS_REAL_PIPER");
        const QString dir = m_tmp.path() + QStringLiteral("/real");
        QDir().mkpath(dir);
        const QString onnx = dir + QLatin1Char('/') + QFileInfo(model).fileName();
        QVERIFY(QFile::copy(model, onnx));
        QVERIFY(QFile::copy(model + QStringLiteral(".json"), onnx + QStringLiteral(".json")));
        QFile(onnx).setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);

        Speech s(nullptr, { dir }, { m_tmp.path() }, QStringLiteral(ESPEAK_DATA));
        s.setLanguage(QStringLiteral("fi-FI"));
        QVERIFY(s.engine().startsWith(QStringLiteral("Piper (")));
        QSignalSpy wav(&s, &Speech::synthesized);
        QSignalSpy err(&s, &Speech::error);
        QElapsedTimer t;
        t.start();
        s.say(QStringLiteral("Käänny oikealle 300 metrin päästä."));
        QTRY_VERIFY_WITH_TIMEOUT(wav.count() == 1 || err.count() > 0, 60000);
        QVERIFY2(err.isEmpty(), err.isEmpty() ? "" : qPrintable(err.first().first().toString()));
        // 16-bit mono: over a second of speech for this sentence.
        const QString path = wav.first().first().toString();
        const QByteArray header = readAll(path).left(44);
        const quint32 rate = quint8(header[24]) | quint8(header[25]) << 8 | quint8(header[26]) << 16;
        const double seconds = double(QFileInfo(path).size() - 44) / (2 * rate);
        qInfo("real voice: %.1f s of speech in %lld ms", seconds, t.elapsed());
        QVERIFY(seconds > 1.0 && seconds < 10.0);
    }
#endif
};

QTEST_MAIN(TestVoices)
#include "tst_voices.moc"
