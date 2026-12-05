/*
 * SailMaps — spoken navigation prompts.
 *
 * Sailfish gives Harbour apps no speech engine (docs/01-research-comaps.md
 * §8): the Jolla Store edition of Pure Maps has no voice for this reason.
 * So:
 *   - Harbour build: `available` is false; navigation shows the prompts and
 *     the app says so in Settings.
 *   - Chum build (SAILMAPS_CHUM), best engine first:
 *       1. Piper (neural voices), when a `piper` executable is installed AND
 *          a voice for the current language is in one of voiceDirs(); the
 *          prompt is synthesised to a WAV file and played with QSoundEffect.
 *       2. espeak-ng (or espeak), which speaks directly.
 *     The engine can change with the language: Piper voices are per language.
 * QML only ever calls say(); the engine choice stays in here.
 */
#ifndef SAILMAPS_SPEECH_H
#define SAILMAPS_SPEECH_H

#include <QObject>
#include <QString>
#include <QStringList>

class QProcess;
class QSoundEffect;

class Speech : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY engineChanged)
    Q_PROPERTY(QString engine READ engine NOTIFY engineChanged)
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged)
    Q_PROPERTY(QString voiceDir READ voiceDir CONSTANT)
public:
    /*! \a voiceDirs and \a searchPath are for tests; empty means the
     *  defaults (voiceDirs() and $PATH). */
    explicit Speech(QObject *parent = nullptr, const QStringList &voiceDirs = QStringList(),
                    const QStringList &searchPath = QStringList());

    bool available() const { return !m_engine.isEmpty(); }
    QString engine() const { return m_engine; }
    QString language() const { return m_language; }
    void setLanguage(const QString &lang);
    /*! Where the user puts Piper voices (inside Sailjail's allowed data dir). */
    QString voiceDir() const { return m_voiceDirs.value(0); }

    /*! The espeak-ng voice for a locale ("fi-FI" -> "fi"); exposed for tests. */
    static QString voiceFor(const QString &locale);
    /*! The Piper model (.onnx with its .onnx.json) for \a locale in \a dirs:
     *  an exact match ("fi_FI-…") first, then the language ("fi_…"), sorted
     *  by name so the choice is stable. Empty if none. */
    static QString piperModelFor(const QString &locale, const QStringList &dirs);
    /*! Default voice directories: the app's data dir, then system-wide. */
    static QStringList defaultVoiceDirs();

public Q_SLOTS:
    /*! Speak \a text, interrupting whatever is being said: a stale prompt
     *  ("in 300 m…") is worse than none. */
    void say(const QString &text);
    void stop();

Q_SIGNALS:
    void languageChanged();
    void engineChanged();
    /*! A Piper prompt is ready in \a wavPath (emitted before it plays). */
    void synthesized(const QString &wavPath);
    void error(const QString &message);

private:
    void chooseEngine();
    void sayEspeak(const QString &text);
    void sayPiper(const QString &text);

    QStringList m_voiceDirs;
    QStringList m_searchPath;
    QString m_espeak;          // espeak-ng / espeak executable
    QString m_piper;           // piper executable
    QString m_piperModel;      // model for the current language
    QString m_engine;
    QString m_language = QStringLiteral("en");
    QProcess *m_proc = nullptr;
    QSoundEffect *m_player = nullptr;
    int m_serial = 0;
};

#endif // SAILMAPS_SPEECH_H
