/*
 * SailMaps — spoken navigation prompts.
 *
 * Sailfish gives Harbour apps no speech engine (docs/01-research-comaps.md
 * §8): the Jolla Store edition of Pure Maps has no voice for this reason.
 * So:
 *   - Harbour build: `available` is false; navigation shows the prompts and
 *     the app says so in Settings.
 *   - Chum build (SAILMAPS_CHUM): speaks through espeak-ng when it is
 *     installed (it is packaged in SailfishOS:Chum). A bundled Piper voice,
 *     as OSM Scout for Sailfish does, is the planned upgrade.
 * QML only ever calls say(); the engine choice stays in here.
 */
#ifndef SAILMAPS_SPEECH_H
#define SAILMAPS_SPEECH_H

#include <QObject>
#include <QString>

class QProcess;

class Speech : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(QString engine READ engine CONSTANT)
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged)
public:
    explicit Speech(QObject *parent = nullptr);

    bool available() const { return !m_program.isEmpty(); }
    QString engine() const { return m_engine; }
    QString language() const { return m_language; }
    void setLanguage(const QString &lang);

    /*! The espeak-ng voice for a locale ("fi-FI" -> "fi"); exposed for tests. */
    static QString voiceFor(const QString &locale);

public Q_SLOTS:
    /*! Speak \a text, interrupting whatever is being said: a stale prompt
     *  ("in 300 m…") is worse than none. */
    void say(const QString &text);
    void stop();

Q_SIGNALS:
    void languageChanged();

private:
    QString m_program;
    QString m_engine;
    QString m_language = QStringLiteral("en");
    QProcess *m_proc = nullptr;
};

#endif // SAILMAPS_SPEECH_H
