#include "sherpatts.h"

#include "pipervoice.h"

#include <QFile>
#include <QFileInfo>
#include <QThread>

#include <sherpa-onnx/c-api/c-api.h>

#include <cstring>

class SherpaWorker : public QObject
{
    Q_OBJECT
public:
    SherpaWorker(const QString &espeakData, std::atomic<int> *latest)
        : m_data(espeakData)
        , m_latest(latest)
    {}
    ~SherpaWorker() { unload(); }

public Q_SLOTS:
    void run(int serial, const QString &model, const QString &text, const QString &wav)
    {
        if (serial != m_latest->load())
            return; // superseded while queued
        QString error;
        if (!load(model, &error)) {
            emit done(serial, QString(), error);
            return;
        }
        SherpaOnnxGenerationConfig gen;
        std::memset(&gen, 0, sizeof gen);
        gen.sid = 0;
        gen.speed = 1.0f;
        gen.silence_scale = 0.2f;
        Abort abort{serial, m_latest};
        const QByteArray utf8 = text.toUtf8();
        const SherpaOnnxGeneratedAudio *audio = SherpaOnnxOfflineTtsGenerateWithConfig(
            m_tts, utf8.constData(), &gen, &SherpaWorker::progress, &abort);
        if (serial != m_latest->load()) {
            if (audio)
                SherpaOnnxDestroyOfflineTtsGeneratedAudio(audio);
            return;
        }
        if (!audio || audio->n <= 0) {
            error = QStringLiteral("The voice produced no sound");
        } else if (!SherpaOnnxWriteWave(audio->samples,
                                        audio->n,
                                        audio->sample_rate,
                                        QFile::encodeName(wav).constData())) {
            error = QStringLiteral("Cannot write %1").arg(wav);
        }
        if (audio)
            SherpaOnnxDestroyOfflineTtsGeneratedAudio(audio);
        emit done(serial, error.isEmpty() ? wav : QString(), error);
    }

Q_SIGNALS:
    void done(int serial, const QString &wav, const QString &error);

private:
    struct Abort
    {
        int serial;
        std::atomic<int> *latest;
    };

    static int32_t progress(const float *, int32_t, float, void *arg)
    {
        const Abort *a = static_cast<const Abort *>(arg);
        return a->serial == a->latest->load() ? 1 : 0; // 0 stops sherpa
    }

    bool load(const QString &model, QString *error)
    {
        if (m_tts && model == m_model)
            return true;
        unload();
        if (!QFileInfo::exists(model)) {
            *error = QStringLiteral("Voice not found: %1").arg(model);
            return false;
        }
        const QByteArray onnx = QFile::encodeName(model);
        const QByteArray tokens = QFile::encodeName(PiperVoice::tokensPath(model));
        const QByteArray data = QFile::encodeName(m_data);
        SherpaOnnxOfflineTtsConfig cfg;
        std::memset(&cfg, 0, sizeof cfg);
        cfg.model.vits.model = onnx.constData();
        cfg.model.vits.tokens = tokens.constData();
        cfg.model.vits.data_dir = data.constData();
        cfg.model.vits.noise_scale = 0.667f;
        cfg.model.vits.noise_scale_w = 0.8f;
        cfg.model.vits.length_scale = 1.0f;
        cfg.model.num_threads = qBound(1, QThread::idealThreadCount(), 4);
        cfg.model.provider = "cpu";
        cfg.max_num_sentences = 1;
        // sherpa returns null on a bad model or data dir (and logs why).
        m_tts = SherpaOnnxCreateOfflineTts(&cfg);
        if (!m_tts) {
            *error = QStringLiteral("Cannot load the voice %1")
                         .arg(QFileInfo(model).completeBaseName());
            return false;
        }
        m_model = model;
        return true;
    }

    void unload()
    {
        if (m_tts)
            SherpaOnnxDestroyOfflineTts(m_tts);
        m_tts = nullptr;
        m_model.clear();
    }

    QString m_data;
    std::atomic<int> *m_latest;
    const SherpaOnnxOfflineTts *m_tts = nullptr;
    QString m_model;
};

SherpaTts::SherpaTts(const QString &espeakData, QObject *parent)
    : QObject(parent)
    , m_thread(new QThread(this))
    , m_latest(0)
{
    m_worker = new SherpaWorker(espeakData, &m_latest);
    m_worker->moveToThread(m_thread);
    connect(m_thread, &QThread::finished, m_worker, &QObject::deleteLater);
    connect(m_worker,
            &SherpaWorker::done,
            this,
            [this](int serial, const QString &wav, const QString &error) {
                if (serial == m_latest.load())
                    emit finished(serial, wav, error);
            });
    m_thread->start();
}

SherpaTts::~SherpaTts()
{
    cancel();
    m_thread->quit();
    m_thread->wait();
}

int SherpaTts::synthesize(const QString &model, const QString &text, const QString &wav)
{
    const int serial = ++m_latest;
    QMetaObject::invokeMethod(m_worker,
                              "run",
                              Qt::QueuedConnection,
                              Q_ARG(int, serial),
                              Q_ARG(QString, model),
                              Q_ARG(QString, text),
                              Q_ARG(QString, wav));
    return serial;
}

void SherpaTts::cancel()
{
    ++m_latest;
}

#include "sherpatts.moc"
