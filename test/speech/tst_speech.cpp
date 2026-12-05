/*
 * Speech engine choice and the Piper call, with fake `piper` and `espeak-ng`
 * executables that record how they were called.
 */
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include "speech.h"

class TstSpeech : public QObject
{
    Q_OBJECT
    QTemporaryDir tmp;
    QString bin, voices, log;

    void touch(const QString &path) { QFile f(path); QVERIFY(f.open(QIODevice::WriteOnly)); }
    void script(const QString &name, const QByteArray &body)
    {
        QFile f(bin + QLatin1Char('/') + name);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\n" + body);
        f.close();
        f.setPermissions(f.permissions() | QFileDevice::ExeOwner | QFileDevice::ExeUser);
    }
    QString readLog()
    {
        QFile f(log);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
    }

private Q_SLOTS:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        bin = tmp.path() + QStringLiteral("/bin");
        voices = tmp.path() + QStringLiteral("/voices");
        log = tmp.path() + QStringLiteral("/calls.log");
        QDir().mkpath(bin);
        QDir().mkpath(voices);
        // piper: log args and stdin, write a non-empty "WAV" to -f.
        script(QStringLiteral("piper"),
               "out=; prev=\nfor a in \"$@\"; do [ \"$prev\" = -f ] && out=\"$a\"; prev=\"$a\"; done\n"
               "echo \"piper $*\" >> '" + log.toUtf8() + "'\n"
               "echo \"stdin $(cat)\" >> '" + log.toUtf8() + "'\n"
               "printf 'RIFF....WAVE' > \"$out\"\n");
        script(QStringLiteral("espeak-ng"), "echo \"espeak $*\" >> '" + log.toUtf8() + "'\n");
    }

    void modelChoice()
    {
        QTemporaryDir d;
        const QString p = d.path() + QLatin1Char('/');
        for (const char *n : { "fi_FI-harri-medium", "en_GB-alan-low", "en_US-amy-medium", "de_DE-thorsten-high" }) {
            touch(p + QLatin1String(n) + QStringLiteral(".onnx"));
            touch(p + QLatin1String(n) + QStringLiteral(".onnx.json"));
        }
        touch(p + QStringLiteral("sv_SE-nst-medium.onnx"));   // no config: unusable
        const QStringList dirs { d.path() };
        QCOMPARE(QFileInfo(Speech::piperModelFor(QStringLiteral("fi-FI"), dirs)).fileName(), QStringLiteral("fi_FI-harri-medium.onnx"));
        QCOMPARE(QFileInfo(Speech::piperModelFor(QStringLiteral("en_US"), dirs)).fileName(), QStringLiteral("en_US-amy-medium.onnx"));
        QCOMPARE(QFileInfo(Speech::piperModelFor(QStringLiteral("en-GB"), dirs)).fileName(), QStringLiteral("en_GB-alan-low.onnx"));
        // No voice for the region: any voice of the language.
        QCOMPARE(QFileInfo(Speech::piperModelFor(QStringLiteral("de-AT"), dirs)).fileName(), QStringLiteral("de_DE-thorsten-high.onnx"));
        QVERIFY(Speech::piperModelFor(QStringLiteral("sv-SE"), dirs).isEmpty());
        QVERIFY(Speech::piperModelFor(QStringLiteral("it-IT"), dirs).isEmpty());
        QVERIFY(Speech::piperModelFor(QString(), dirs).isEmpty());
    }

    void espeakWithoutVoices()
    {
        Speech s(nullptr, { voices }, { bin });
        QVERIFY(s.available());
        QCOMPARE(s.engine(), QStringLiteral("espeak-ng"));
        QCOMPARE(s.voiceDir(), voices);
        QFile::remove(log);
        s.say(QStringLiteral("Turn right"));
        QTRY_VERIFY(readLog().contains(QStringLiteral("espeak -v en -s 165 Turn right")));
    }

    void piperWhenAVoiceMatches()
    {
        touch(voices + QStringLiteral("/fi_FI-test-medium.onnx"));
        touch(voices + QStringLiteral("/fi_FI-test-medium.onnx.json"));
        Speech s(nullptr, { voices }, { bin });
        QSignalSpy engine(&s, &Speech::engineChanged);
        QCOMPARE(s.engine(), QStringLiteral("espeak-ng"));          // default "en"
        s.setLanguage(QStringLiteral("fi-FI"));
        QCOMPARE(s.engine(), QStringLiteral("Piper (fi_FI-test-medium)"));
        QCOMPARE(engine.count(), 1);

        QFile::remove(log);
        QSignalSpy done(&s, &Speech::synthesized);
        s.say(QStringLiteral("Käänny oikealle"));
        QTRY_COMPARE(done.count(), 1);
        const QString wav = done.at(0).at(0).toString();
        QVERIFY(QFileInfo(wav).size() > 0);
        const QString calls = readLog();
        QVERIFY2(calls.contains(QStringLiteral("piper -m ") + voices + QStringLiteral("/fi_FI-test-medium.onnx -f ") + wav), qPrintable(calls));
        QVERIFY2(calls.contains(QStringLiteral("stdin Käänny oikealle")), qPrintable(calls));

        // Back to a language without a Piper voice: espeak again.
        s.setLanguage(QStringLiteral("it-IT"));
        QCOMPARE(s.engine(), QStringLiteral("espeak-ng"));
        QCOMPARE(engine.count(), 2);
    }

    void stopDropsAPendingPrompt()
    {
        script(QStringLiteral("piper"), "sleep 1; for a in \"$@\"; do :; done\n");
        Speech s(nullptr, { voices }, { bin });
        s.setLanguage(QStringLiteral("fi-FI"));
        QSignalSpy done(&s, &Speech::synthesized);
        QSignalSpy err(&s, &Speech::error);
        s.say(QStringLiteral("In 300 m, turn right"));
        s.stop();
        QTest::qWait(1500);
        QCOMPARE(done.count(), 0);
        QCOMPARE(err.count(), 0);
    }

    /* With SAILMAPS_REAL_PIPER=<dir with a fi_FI voice> and a real `piper`
     * on $PATH (CI installs both): the real CLI accepts our flags and writes
     * a playable WAV. */
    void realPiper()
    {
        const QString dir = QString::fromLocal8Bit(qgetenv("SAILMAPS_REAL_PIPER"));
        if (dir.isEmpty())
            QSKIP("set SAILMAPS_REAL_PIPER to a directory with a Piper voice");
        Speech s(nullptr, { dir });
        s.setLanguage(QStringLiteral("fi-FI"));
        QVERIFY2(s.engine().startsWith(QStringLiteral("Piper")), qPrintable(s.engine()));
        QSignalSpy done(&s, &Speech::synthesized);
        QSignalSpy err(&s, &Speech::error);
        s.say(QStringLiteral("Sadan metrin päästä käänny oikealle."));
        QTRY_VERIFY_WITH_TIMEOUT(done.count() == 1 || err.count() == 1, 60000);
        QVERIFY2(err.isEmpty(), err.isEmpty() ? "" : qPrintable(err.at(0).at(0).toString()));
        QFile wav(done.at(0).at(0).toString());
        QVERIFY(wav.open(QIODevice::ReadOnly));
        const QByteArray head = wav.read(12);
        QVERIFY(head.startsWith("RIFF") && head.endsWith("WAVE"));
        QVERIFY2(wav.size() > 22050, "less than half a second of audio");
    }

    void noEngineAtAll()
    {
        Speech s(nullptr, { voices }, { tmp.path() + QStringLiteral("/nothing") });
        QVERIFY(!s.available());
        s.say(QStringLiteral("ignored"));   // must not crash
    }
};

QTEST_GUILESS_MAIN(TstSpeech)
#include "tst_speech.moc"
