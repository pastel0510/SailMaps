#include "networkfactory.h"

#include <QDir>
#include <QNetworkConfigurationManager>
#include <QNetworkDiskCache>
#include <QNetworkRequest>
#include <QStandardPaths>

#include "appinfo.h"

static QAtomicInt s_forceOffline(0);

void MapsNetworkAccessManager::setForceOffline(bool offline)
{
    s_forceOffline.store(offline ? 1 : 0);
}

bool MapsNetworkAccessManager::isOffline()
{
    if (s_forceOffline.load())
        return true;
    // QNetworkConfigurationManager is cheap to construct, and on Sailfish
    // it is backed by connman's state.
    QNetworkConfigurationManager mgr;
    return !mgr.isOnline();
}

MapsNetworkAccessManager::MapsNetworkAccessManager(const QString &cacheDir,
                                                   qint64 cacheBytes,
                                                   QObject *parent)
    : QNetworkAccessManager(parent)
{
    if (!cacheDir.isEmpty()) {
        QDir().mkpath(cacheDir);
        QNetworkDiskCache *cache = new QNetworkDiskCache(this);
        cache->setCacheDirectory(cacheDir);
        cache->setMaximumCacheSize(cacheBytes);
        setCache(cache);
    }
}

QNetworkReply *MapsNetworkAccessManager::createRequest(Operation op,
                                                       const QNetworkRequest &request,
                                                       QIODevice *outgoingData)
{
    QNetworkRequest req(request);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral(SAILMAPS_USER_AGENT));
    // Follow redirects within the same scheme only: a tile server moving to
    // a CDN is normal, a downgrade to http is not.
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);

    if (op == GetOperation) {
        if (isOffline()) {
            // Offline: whatever the cache has, even if stale, rather than an
            // error. A missing tile fails fast instead of timing out.
            req.setAttribute(QNetworkRequest::CacheLoadControlAttribute,
                             QNetworkRequest::AlwaysCache);
        } else if (req.attribute(QNetworkRequest::CacheLoadControlAttribute).isNull()) {
            req.setAttribute(QNetworkRequest::CacheLoadControlAttribute,
                             QNetworkRequest::PreferNetwork);
        }
    } else {
        // Routing and search answers are not reusable; keep them out.
        req.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    }
    return QNetworkAccessManager::createRequest(op, req, outgoingData);
}

MapsNetworkAccessManagerFactory::MapsNetworkAccessManagerFactory(const QString &cacheRoot,
                                                                 qint64 cacheBytes)
    : m_root(cacheRoot)
    , m_bytes(cacheBytes)
    , m_count(0)
{
    if (m_root.isEmpty())
        m_root = QStandardPaths::writableLocation(QStandardPaths::CacheLocation)
                 + QStringLiteral("/http");
}

QNetworkAccessManager *MapsNetworkAccessManagerFactory::create(QObject *parent)
{
    // One directory per manager (see the header). The first manager (the
    // engine's own) gets "0", the image loader "1"; they are stable across
    // runs because QML creates them in the same order every time.
    const int n = m_count.fetchAndAddOrdered(1);
    return new MapsNetworkAccessManager(m_root + QLatin1Char('/') + QString::number(n),
                                        // Split the budget, but keep the
                                        // image loader's share the larger.
                                        n == 0 ? m_bytes / 8 : m_bytes,
                                        parent);
}
