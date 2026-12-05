/*
 * SailMaps — the network access manager every QML request goes through:
 * XMLHttpRequest from the provider modules and every map tile Image.
 *
 * Two jobs QML cannot do itself:
 *   1. User-Agent. QML's XMLHttpRequest refuses to set it, and Image cannot.
 *      OSM's usage policies require an identifying one.
 *   2. A disk cache for tiles, honouring the servers' Cache-Control (the
 *      tile policy asks for exactly that), and serving stale tiles when the
 *      phone is offline so places already seen stay visible.
 *
 * Qt's QML engine creates one manager per thread (the image loader has its
 * own), and QNetworkDiskCache must not share a directory between instances,
 * so each manager gets its own sub-directory of the cache.
 */
#ifndef SAILMAPS_NETWORKFACTORY_H
#define SAILMAPS_NETWORKFACTORY_H

#include <QAtomicInt>
#include <QNetworkAccessManager>
#include <QQmlNetworkAccessManagerFactory>
#include <QString>

class MapsNetworkAccessManager : public QNetworkAccessManager
{
    Q_OBJECT
public:
    MapsNetworkAccessManager(const QString &cacheDir, qint64 cacheBytes, QObject *parent = nullptr);

    /*! Pretend to be offline (tests); otherwise the system decides. */
    static void setForceOffline(bool offline);
    static bool isOffline();

protected:
    QNetworkReply *createRequest(Operation op,
                                 const QNetworkRequest &request,
                                 QIODevice *outgoingData = nullptr) override;
};

class MapsNetworkAccessManagerFactory : public QQmlNetworkAccessManagerFactory
{
public:
    /*! \a cacheRoot empty: QStandardPaths::CacheLocation. */
    explicit MapsNetworkAccessManagerFactory(const QString &cacheRoot = QString(),
                                             qint64 cacheBytes = 256 * 1024 * 1024);
    QNetworkAccessManager *create(QObject *parent) override;

    QString cacheRoot() const { return m_root; }

private:
    QString m_root;
    qint64 m_bytes;
    QAtomicInt m_count;
};

#endif // SAILMAPS_NETWORKFACTORY_H
