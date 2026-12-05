#include "speech.h"

#include <QProcess>
#include <QStandardPaths>
#include <QStringList>

Speech::Speech(QObject *parent)
    : QObject(parent)
{
#ifdef SAILMAPS_CHUM
    const QStringList candidates = { QStringLiteral("espeak-ng"), QStringLiteral("espeak") };
    for (const QString &c : candidates) {
        const QString path = QStandardPaths::findExecutable(c);
        if (!path.isEmpty()) {
            m_program = path;
            m_engine = c;
            break;
        }
    }
#endif
}

void Speech::setLanguage(const QString &lang)
{
    if (lang == m_language)
        return;
    m_language = lang;
    emit languageChanged();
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

void Speech::say(const QString &text)
{
    if (m_program.isEmpty() || text.trimmed().isEmpty())
        return;
    stop();
    m_proc = new QProcess(this);
    connect(m_proc, static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
            m_proc, &QObject::deleteLater);
    // The text goes in as an argument, never through a shell.
    m_proc->start(m_program, QStringList() << QStringLiteral("-v") << voiceFor(m_language)
                                           << QStringLiteral("-s") << QStringLiteral("165")
                                           << text);
}

void Speech::stop()
{
    if (m_proc) {
        m_proc->disconnect(this);
        if (m_proc->state() != QProcess::NotRunning)
            m_proc->kill();
        m_proc->deleteLater();
        m_proc = nullptr;
    }
}
