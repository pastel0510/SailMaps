/*
 * MapDownloader: the CoMaps map catalogue and downloads of its .mwm files.
 *
 * The catalogue is CoMaps' countries.txt, shipped with the core's data
 * (it pins the map series and data version this build reads). A map is
 * fetched from <server>/maps/<map_series>/<version>/<id>.mwm, the scheme
 * CoMaps' own downloader uses (libs/platform/downloader_utils.cpp), checked
 * against the catalogue's size and SHA-1, and only then moved into the maps
 * directory, so the engine never sees a partial file. One download at a
 * time; the rest wait in a queue. On a network error the next server in
 * the list is tried.
 *
 * Exposed as the context property `mapDownloader` in CONFIG+=comaps builds.
 */
#ifndef SAILMAPS_MAPDOWNLOADER_H
#define SAILMAPS_MAPDOWNLOADER_H

#include <QCryptographicHash>
#include <QFile>
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QVariant>

class QNetworkAccessManager;
class QNetworkReply;

class MapDownloader : public QObject
{
    Q_OBJECT
    // Every downloadable map: [{id, name, group, size}], sorted by group then name.
    Q_PROPERTY(QVariantList catalogue READ catalogue CONSTANT)
    Q_PROPERTY(QString mapSeries READ mapSeries CONSTANT)
    // The data version (yymmdd) of the maps this build downloads.
    Q_PROPERTY(qint64 dataVersion READ dataVersion CONSTANT)
    Q_PROPERTY(QStringList servers READ servers WRITE setServers NOTIFY serversChanged)
    // The map being downloaded, or "".
    Q_PROPERTY(QString current READ current NOTIFY stateChanged)
    Q_PROPERTY(QStringList queue READ queue NOTIFY stateChanged)
    Q_PROPERTY(qint64 received READ received NOTIFY progressChanged)
    Q_PROPERTY(qint64 total READ total NOTIFY progressChanged)

public:
    // dataDir holds countries.txt and countries-strings/; maps go to mapsDir.
    MapDownloader(const QString &dataDir,
                  const QString &mapsDir,
                  const QString &language,
                  const QByteArray &userAgent,
                  QObject *parent = nullptr);

    QVariantList catalogue() const { return m_catalogue; }
    QString mapSeries() const { return m_series; }
    qint64 dataVersion() const { return m_version; }
    QStringList servers() const { return m_servers; }
    void setServers(const QStringList &servers);
    QString current() const { return m_current; }
    QStringList queue() const { return m_queue; }
    qint64 received() const { return m_received; }
    qint64 total() const { return m_total; }

    // The URL a map would be fetched from (tests, and the page's details).
    Q_INVOKABLE QString urlFor(const QString &id, int server = 0) const;
    Q_INVOKABLE QString nameOf(const QString &id) const;
    Q_INVOKABLE qint64 sizeOf(const QString &id) const;
    Q_INVOKABLE void download(const QString &id);
    // Stops the download of `id`, or takes it out of the queue.
    Q_INVOKABLE void cancel(const QString &id);
    // Deletes an installed map. Returns false if it could not.
    Q_INVOKABLE bool remove(const QString &id);

    // CoMaps' own mirrors, from its private.h (DEFAULT_URLS_JSON).
    static QStringList defaultServers();

signals:
    void serversChanged();
    void stateChanged();
    void progressChanged();
    // A map was installed or removed: the engine should re-scan.
    void mapsChanged();
    void finished(const QString &id);
    void failed(const QString &id, const QString &message);

private slots:
    void onReadyRead();
    void onFinished();
    void onProgress(qint64 received, qint64 total);

private:
    void next();
    void start();
    void fail(const QString &message);

    struct Entry
    {
        QString name, group;
        qint64 size;
        QByteArray sha1;
    };
    QHash<QString, Entry> m_entries;
    QVariantList m_catalogue;
    QString m_series;
    qint64 m_version = 0;
    QString m_mapsDir;
    QByteArray m_userAgent;
    QStringList m_servers;
    QNetworkAccessManager *m_nam;

    QString m_current;
    QStringList m_queue;
    int m_server = 0;
    QPointer<QNetworkReply> m_reply;
    QFile m_file;
    QCryptographicHash m_hash{QCryptographicHash::Sha1};
    qint64 m_received = 0, m_total = 0;
};

#endif
