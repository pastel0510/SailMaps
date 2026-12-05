#include "speech.h"

#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <QStringList>
#include <QUrl>

#if defined(SAILMAPS_CHUM) || defined(SAILMAPS_VOICES)
#define SAILMAPS_PLAYBACK
#include <QSoundEffect>
#endif

#ifdef SAILMAPS_VOICES
#include "voices/pipervoice.h"
#include "voices/sherpatts.h"
#endif

Speech::Speech(QObject *parent,
               const QStringList &voiceDirs,
               const QStringList &searchPath,
               const QString &espeakData)
    : QObject(parent)
    , m_voiceDirs(voiceDirs.isEmpty() ? defaultVoiceDirs() : voiceDirs)
    , m_searchPath(searchPath)
{
#ifdef SAILMAPS_VOICES
    if (QFileInfo(espeakData + QStringLiteral("/phontab")).isFile()) {
        m_builtIn = new SherpaTts(espeakData, this);
        connect(m_builtIn,
                &SherpaTts::finished,
                this,
                [this](int, const QString &wav, const QString &message) {
                    if (wav.isEmpty()) {
                        emit error(message);
                        return;
                    }
                    emit synthesized(wav);
                    play(wav);
                });
    }
#else
    Q_UNUSED(espeakData)
#endif
#ifdef SAILMAPS_CHUM
    for (const QString &c : {QStringLiteral("espeak-ng"), QStringLiteral("espeak")}) {
        m_espeak = QStandardPaths::findExecutable(c, m_searchPath);
        if (!m_espeak.isEmpty())
            break;
    }
    m_piper = QStandardPaths::findExecutable(QStringLiteral("piper"), m_searchPath);
#endif
    chooseEngine();
}

QStringList Speech::defaultVoiceDirs()
{
    // ~/.local/share/org.sailmaps/SailMaps/voices is inside what Sailjail
    // lets the app read (the desktop file's OrganizationName/ApplicationName).
    QStringList dirs;
    const QString data = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (!data.isEmpty())
        dirs << data + QStringLiteral("/voices");
    dirs << QStringLiteral("/usr/share/piper-voices");
    return dirs;
}

void Speech::setLanguage(const QString &lang)
{
    if (lang == m_language)
        return;
    m_language = lang;
    emit languageChanged();
    chooseEngine();
}

bool Speech::piperVoices() const
{
    return m_builtIn || !m_piper.isEmpty();
}

void Speech::chooseEngine()
{
    const QString before = m_engine;
    m_useBuiltIn = false;
    m_piperModel = piperVoices() ? piperModelFor(m_language, m_voiceDirs) : QString();
#ifdef SAILMAPS_VOICES
    if (m_builtIn && !m_piperModel.isEmpty()) {
        QString why;
        m_useBuiltIn = PiperVoice::prepare(m_piperModel, &why);
        if (!m_useBuiltIn) {
            emit error(why);
            if (m_piper.isEmpty())
                m_piperModel.clear();
        }
    }
#endif
    if (!m_piperModel.isEmpty())
        m_engine = QStringLiteral("Piper (%1)").arg(QFileInfo(m_piperModel).completeBaseName());
    else if (!m_espeak.isEmpty())
        m_engine = QFileInfo(m_espeak).fileName();
    else
        m_engine.clear();
    if (m_engine != before)
        emit engineChanged();
}

QString Speech::voiceFor(const QString &locale)
{
    QString l = locale;
    l.replace(QLatin1Char('_'), QLatin1Char('-'));
    const QString lang = l.section(QLatin1Char('-'), 0, 0).toLower();
    // espeak-ng names a few voices by region.
    if (l.compare(QLatin1String("en-US"), Qt::CaseInsensitive) == 0)
        return QStringLiteral("en-us");
    if (l.compare(QLatin1String("pt-BR"), Qt::CaseInsensitive) == 0)
        return QStringLiteral("pt-br");
    return lang.isEmpty() ? QStringLiteral("en") : lang;
}

QString Speech::piperModelFor(const QString &locale, const QStringList &dirs)
{
    // Piper voices are named <lang>_<REGION>-<name>-<quality>.onnx.
    QString l = locale;
    l.replace(QLatin1Char('-'), QLatin1Char('_'));
    const QString lang = l.section(QLatin1Char('_'), 0, 0).toLower();
    const QString region = l.section(QLatin1Char('_'), 1, 1).toUpper();
    if (lang.isEmpty())
        return QString();
    QString exact, partial;
    for (const QString &d : dirs) {
        QDir dir(d);
        QStringList models = dir.entryList({QStringLiteral("*.onnx")}, QDir::Files, QDir::Name);
        for (const QString &m : models) {
            if (!QFileInfo::exists(dir.filePath(m + QStringLiteral(".json"))))
                continue; // Piper needs the config next to the model
            const QString code = m.section(QLatin1Char('-'), 0, 0); // "fi_FI"
            if (code.section(QLatin1Char('_'), 0, 0).toLower() != lang)
                continue;
            if (!region.isEmpty() && code.section(QLatin1Char('_'), 1, 1).toUpper() == region) {
                if (exact.isEmpty())
                    exact = dir.filePath(m);
            } else if (partial.isEmpty()) {
                partial = dir.filePath(m);
            }
        }
    }
    return exact.isEmpty() ? partial : exact;
}

void Speech::say(const QString &text)
{
    if (!available() || text.trimmed().isEmpty())
        return;
    stop();
    if (m_useBuiltIn)
        sayBuiltIn(text);
    else if (!m_piperModel.isEmpty())
        sayPiper(text);
    else
        sayEspeak(text);
}

void Speech::sayEspeak(const QString &text)
{
    m_proc = new QProcess(this);
    connect(m_proc,
            static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
            m_proc,
            &QObject::deleteLater);
    // The text goes in as an argument, never through a shell.
    m_proc->start(m_espeak,
                  QStringList() << QStringLiteral("-v") << voiceFor(m_language)
                                << QStringLiteral("-s") << QStringLiteral("165") << text);
}

QString Speech::nextWav()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    QDir().mkpath(dir);
    // Alternate between two files so a new prompt never overwrites the one
    // QSoundEffect may still hold open.
    return QStringLiteral("%1/prompt-%2.wav").arg(dir).arg(++m_serial % 2);
}

void Speech::play(const QString &wav)
{
#ifdef SAILMAPS_PLAYBACK
    if (!m_player)
        m_player = new QSoundEffect(this);
    m_player->setSource(QUrl()); // force a reload of the same path
    m_player->setSource(QUrl::fromLocalFile(wav));
    m_player->play();
#else
    Q_UNUSED(wav)
#endif
}

void Speech::sayBuiltIn(const QString &text)
{
#ifdef SAILMAPS_VOICES
    m_builtIn->synthesize(m_piperModel, text, nextWav());
#else
    Q_UNUSED(text)
#endif
}

void Speech::sayPiper(const QString &text)
{
    // Short flags: both the C++ piper and the Python piper1 accept
    // -m <model> -f <output.wav> and read the text from stdin.
    const QString wav = nextWav();
    QProcess *proc = new QProcess(this);
    m_proc = proc;
    connect(proc,
            static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
            this,
            [this, proc, wav](int code, QProcess::ExitStatus status) {
                proc->deleteLater();
                if (m_proc != proc)
                    return; // stopped or superseded
                m_proc = nullptr;
                if (status != QProcess::NormalExit || code != 0 || !QFileInfo(wav).size()) {
                    emit error(QStringLiteral("piper failed: ")
                               + QString::fromLocal8Bit(proc->readAllStandardError()).trimmed());
                    return;
                }
                emit synthesized(wav);
                play(wav);
            });
    proc->start(m_piper,
                QStringList() << QStringLiteral("-m") << m_piperModel << QStringLiteral("-f")
                              << wav);
    proc->write(text.toUtf8());
    proc->write("\n");
    proc->closeWriteChannel();
}

void Speech::stop()
{
    if (m_proc) {
        QProcess *p = m_proc;
        m_proc = nullptr;
        p->disconnect(this);
        if (p->state() != QProcess::NotRunning) {
            p->kill();
            p->waitForFinished(200); // SIGKILL: reaped almost at once
        }
        p->deleteLater();
    }
#ifdef SAILMAPS_VOICES
    if (m_builtIn)
        m_builtIn->cancel();
#endif
#ifdef SAILMAPS_PLAYBACK
    if (m_player)
        m_player->stop();
#endif
}
