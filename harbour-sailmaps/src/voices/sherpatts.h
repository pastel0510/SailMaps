/*
 * SailMaps — Piper voices inside the app, through sherpa-onnx's C API.
 *
 * Built only with CONFIG+=voices (voices.pri), which links
 * libsherpa-onnx-c-api.so and libonnxruntime.so from
 * /usr/share/harbour-sailmaps/lib. sherpa-onnx phonemises with its built-in
 * espeak-ng, reading the espeak-ng-data installed with the app.
 *
 * Synthesis runs on one worker thread and writes a WAV file; Speech plays
 * it. A newer request supersedes an older one: a request still queued is
 * dropped, and a running one stops at its next sentence.
 */
#ifndef SAILMAPS_SHERPATTS_H
#define SAILMAPS_SHERPATTS_H

#include <QObject>
#include <QString>

#include <atomic>

class QThread;
class SherpaWorker;

class SherpaTts : public QObject
{
    Q_OBJECT
public:
    explicit SherpaTts(const QString &espeakData, QObject *parent = nullptr);
    ~SherpaTts();

    /*! Speak \a text with the voice \a model (prepared by
     *  PiperVoice::prepare) into \a wav. Returns the request's serial;
     *  finished() reports it unless a newer request or cancel() came first. */
    int synthesize(const QString &model, const QString &text, const QString &wav);
    void cancel();

Q_SIGNALS:
    void finished(int serial, const QString &wav, const QString &error);

private:
    QThread *m_thread;
    SherpaWorker *m_worker;
    std::atomic<int> m_latest;
};

#endif // SAILMAPS_SHERPATTS_H
