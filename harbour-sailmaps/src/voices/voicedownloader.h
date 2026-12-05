/*
 * SailMaps — downloading Piper voices.
 *
 * The catalogue is Piper's own voices.json, from the rhasspy/piper-voices
 * repository on Hugging Face. It lists every voice with its language,
 * quality and files, each with a size and MD5:
 *
 *   <server>/voices.json
 *   <server>/<path in voices.json>     e.g. fi/fi_FI/harri/medium/fi_FI-harri-medium.onnx
 *
 * A voice is the .onnx and its .onnx.json, plus its MODEL_CARD (licence
 * and credits), kept as <key>.model-card.txt. Each is written as
 * <name>.download, checked against the catalogue and only then renamed, the
 * model before its config, so Speech never sees half a voice (it ignores a
 * model without a config). The voice is then made ready for the built-in
 * engine (PiperVoice::prepare). The same files serve a `piper` executable.
 *
 * Plain Qt; Settings shows it when Speech.piperVoices is true.
 */
#ifndef SAILMAPS_VOICEDOWNLOADER_H
#define SAILMAPS_VOICEDOWNLOADER_H

#include <QCryptographicHash>
#include <QFile>
#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QVariant>

class QNetworkAccessManager;
class QNetworkReply;

class VoiceDownloader : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString server READ server WRITE setServer NOTIFY serverChanged)
    // The locale whose voices `voices` lists ("fi_FI", "fi-FI" or "fi").
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged)
    // Voices of `language`, region first: [{key, name, quality, region,
    // country, size, installed}].
    Q_PROPERTY(QVariantList voices READ voices NOTIFY voicesChanged)
    // Installed voice keys, all languages.
    Q_PROPERTY(QStringList installed READ installed NOTIFY voicesChanged)
    Q_PROPERTY(bool hasCatalogue READ hasCatalogue NOTIFY voicesChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY stateChanged)
    Q_PROPERTY(QString current READ current NOTIFY stateChanged)
    Q_PROPERTY(qint64 received READ received NOTIFY progressChanged)
    Q_PROPERTY(qint64 total READ total NOTIFY progressChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)

public:
    // Voices go to voiceDir; the catalogue is cached in cacheDir.
    VoiceDownloader(const QString &voiceDir,
                    const QString &cacheDir,
                    const QByteArray &userAgent,
                    QObject *parent = nullptr);

    QString server() const { return m_server; }
    void setServer(const QString &server);
    QString language() const { return m_language; }
    void setLanguage(const QString &language);
    QVariantList voices() const;
    QStringList installed() const;
    bool hasCatalogue() const { return !m_catalogue.isEmpty(); }
    bool loading() const { return m_loading; }
    QString current() const { return m_current; }
    qint64 received() const { return m_received; }
    qint64 total() const { return m_total; }
    QString error() const { return m_error; }

    // Fetch voices.json again (the cached copy is used until then).
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void download(const QString &key);
    Q_INVOKABLE void cancel();
    // Deletes an installed voice. Returns false if it could not.
    Q_INVOKABLE bool remove(const QString &key);
    // The voice's model card (its licence, dataset and authors), downloaded
    // with it; empty if it had none.
    Q_INVOKABLE QString modelCard(const QString &key) const;
    static QString modelCardPath(const QString &voiceDir, const QString &key);

    static QString defaultServer();

signals:
    void serverChanged();
    void languageChanged();
    void stateChanged();
    void progressChanged();
    // The catalogue or the installed set changed: Speech should re-scan.
    void voicesChanged();
    void finished(const QString &key);
    void failed(const QString &key, const QString &message);

private:
    // path: in the catalogue; name: the installed file's name.
    struct File
    {
        QString path, name;
        qint64 size = 0;
        QByteArray md5;
    };
    bool files(const QString &key, File *model, File *config, File *card = nullptr) const;
    bool loadCatalogue(const QByteArray &json);
    void startFile();
    void onFileFinished();
    void finish(const QString &message);

    QString m_voiceDir, m_cacheDir, m_server, m_language, m_error, m_current;
    QByteArray m_userAgent;
    QJsonObject m_catalogue;
    QNetworkAccessManager *m_nam;
    bool m_loading = false;
    QPointer<QNetworkReply> m_reply;
    QPointer<QNetworkReply> m_catalogueReply;
    QList<File> m_pending; // files of m_current still to fetch
    QStringList m_fetched; // their .download paths, in order
    QFile m_out;
    QCryptographicHash m_hash{QCryptographicHash::Md5};
    qint64 m_received = 0, m_total = 0, m_done = 0;
};

#endif // SAILMAPS_VOICEDOWNLOADER_H
