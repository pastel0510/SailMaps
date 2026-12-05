#include "comapsengine.h"
#include "comapscore.h"

#include <QDir>
#include <QFileInfo>
#include <QMutex>
#include <QMutexLocker>

using sailmaps::comaps::Core;

/*
 * Lives on CoMapsEngine's thread and owns the Core. Requests arrive as
 * queued slot calls, so they run one at a time in order; cancel() is called
 * directly from the UI thread and is guarded by a mutex.
 */
class CoMapsWorker : public QObject
{
    Q_OBJECT
public:
    CoMapsWorker() {}

    // UI thread.
    void cancel(int id)
    {
        QMutexLocker l(&m_mutex);
        m_cancelled.insert(id);
        if (id == m_runningRoute && m_core)
            m_core->CancelRoute();
        if (m_searchHandles.contains(id) && m_core)
            m_core->CancelSearch(m_searchHandles.take(id));
    }

public slots:
    void load()
    {
        std::string error;
        Core *core = new Core;
        if (!core->Load(error)) {
            delete core;
            emit loaded(QString::fromStdString(error), QVariantList());
            return;
        }
        {
            QMutexLocker l(&m_mutex);
            m_core.reset(core);
        }
        emit loaded(QString(), mapList());
    }

    void reload()
    {
        if (!m_core)
            return;
        m_core->Reload();
        emit mapsChanged(mapList());
    }

    void route(int id, const QVariantList &waypoints, const QVariantMap &opts)
    {
        {
            QMutexLocker l(&m_mutex);
            if (m_cancelled.remove(id))
                return;
            m_runningRoute = id;
        }
        std::vector<sailmaps::comaps::Waypoint> wps;
        for (const QVariant &v : waypoints) {
            const QVariantMap m = v.toMap();
            sailmaps::comaps::Waypoint w;
            w.lat = m.value(QStringLiteral("lat")).toDouble();
            w.lon = m.value(QStringLiteral("lon")).toDouble();
            const QVariant h = m.value(QStringLiteral("heading"));
            w.hasHeading = h.isValid() && !h.isNull() && h.canConvert<double>();
            w.heading = w.hasHeading ? h.toDouble() : 0;
            wps.push_back(w);
        }
        sailmaps::comaps::RouteResult r;
        std::string error;
        bool ok = m_core
                  && m_core->Route(wps,
                                   opts.value(QStringLiteral("profile")).toString().toStdString(),
                                   opts.value(QStringLiteral("lang")).toString().toStdString(),
                                   r,
                                   error);
        if (!m_core)
            error = "CoMaps data did not load";
        {
            QMutexLocker l(&m_mutex);
            m_runningRoute = 0;
            if (m_cancelled.remove(id))
                return;
        }
        if (!ok) {
            emit routed(id, QVariant(), QString::fromStdString(error));
            return;
        }
        QVariantList points, timeAt;
        for (size_t i = 0; i < r.lats.size(); ++i) {
            QVariantMap p;
            p.insert(QStringLiteral("lat"), r.lats[i]);
            p.insert(QStringLiteral("lon"), r.lons[i]);
            points.append(p);
            timeAt.append(r.timeAt[i]);
        }
        QVariantList maneuvers;
        for (const auto &m : r.maneuvers) {
            QVariantMap mm;
            mm.insert(QStringLiteral("type"), QString::fromStdString(m.type));
            mm.insert(QStringLiteral("index"), int(m.index));
            mm.insert(QStringLiteral("instruction"), QString::fromStdString(m.instruction));
            mm.insert(QStringLiteral("street"), QString::fromStdString(m.street));
            mm.insert(QStringLiteral("exit"), m.exit);
            maneuvers.append(mm);
        }
        QVariantMap route;
        route.insert(QStringLiteral("points"), points);
        route.insert(QStringLiteral("timeAt"), timeAt);
        route.insert(QStringLiteral("length"), r.length);
        route.insert(QStringLiteral("duration"), r.duration);
        route.insert(QStringLiteral("maneuvers"), maneuvers);
        emit routed(id, route, QString());
    }

    void search(int id, const QString &query, const QVariantMap &opts)
    {
        QMutexLocker l(&m_mutex);
        if (m_cancelled.remove(id))
            return;
        if (!m_core) {
            emit searched(id, QVariant(), false);
            return;
        }
        const QVariantMap near = opts.value(QStringLiteral("near")).toMap();
        const bool hasNear = near.contains(QStringLiteral("lat"));
        // The callback runs on a CoMaps search thread; the signal is queued
        // to CoMapsEngine.
        int handle = m_core->Search(
            query.toStdString(),
            hasNear,
            near.value(QStringLiteral("lat")).toDouble(),
            near.value(QStringLiteral("lon")).toDouble(),
            opts.value(QStringLiteral("limit"), 20).toInt(),
            opts.value(QStringLiteral("lang"), QStringLiteral("en")).toString().toStdString(),
            [this, id](const std::vector<sailmaps::comaps::Place> &places, bool cancelled) {
                QVariantList list;
                for (const auto &p : places) {
                    QVariantMap m;
                    m.insert(QStringLiteral("id"), QString::fromStdString(p.id));
                    m.insert(QStringLiteral("name"), QString::fromStdString(p.name));
                    m.insert(QStringLiteral("label"), QString::fromStdString(p.label));
                    m.insert(QStringLiteral("category"), QString::fromStdString(p.category));
                    m.insert(QStringLiteral("lat"), p.lat);
                    m.insert(QStringLiteral("lon"), p.lon);
                    list.append(m);
                }
                {
                    QMutexLocker l(&m_mutex);
                    m_searchHandles.remove(id);
                }
                emit searched(id, list, cancelled);
            });
        if (handle)
            m_searchHandles.insert(id, handle);
    }

signals:
    void loaded(const QString &error, const QVariantList &maps);
    void mapsChanged(const QVariantList &maps);
    void routed(int id, const QVariant &route, const QString &error);
    void searched(int id, const QVariant &places, bool cancelled);

private:
    QVariantList mapList() const
    {
        QVariantList list;
        const QString dir = QString::fromStdString(m_mapsDir);
        for (const auto &m : m_core->Maps()) {
            QVariantMap v;
            const QString name = QString::fromStdString(m.name);
            v.insert(QStringLiteral("name"), name);
            v.insert(QStringLiteral("version"), qint64(m.version));
            v.insert(QStringLiteral("south"), m.south);
            v.insert(QStringLiteral("west"), m.west);
            v.insert(QStringLiteral("north"), m.north);
            v.insert(QStringLiteral("east"), m.east);
            v.insert(QStringLiteral("size"),
                     QFileInfo(dir + QLatin1Char('/') + name + QStringLiteral(".mwm")).size());
            list.append(v);
        }
        return list;
    }

public:
    std::string m_mapsDir;

private:
    // m_core is created on the worker thread; the mutex makes it visible to
    // cancel() on the UI thread.
    QMutex m_mutex{QMutex::Recursive}; // Search() may answer synchronously
    std::unique_ptr<Core> m_core;
    int m_runningRoute = 0;
    QSet<int> m_cancelled;
    QHash<int, int> m_searchHandles;
};

CoMapsEngine::CoMapsEngine(const QString &dataDir,
                           const QString &mapsDir,
                           const QString &configDir,
                           QObject *parent)
    : QObject(parent)
    , m_dataDir(dataDir)
    , m_mapsDir(mapsDir)
    , m_worker(new CoMapsWorker)
{
    const QString prepareError = prepare(dataDir, mapsDir, configDir);
    m_worker->m_mapsDir = QDir(mapsDir).absolutePath().toStdString();

    m_worker->moveToThread(&m_thread);
    connect(&m_thread, &QThread::finished, m_worker, &QObject::deleteLater);
    connect(m_worker, &CoMapsWorker::loaded, this, &CoMapsEngine::onLoaded);
    connect(m_worker, &CoMapsWorker::mapsChanged, this, &CoMapsEngine::onMaps);
    connect(m_worker, &CoMapsWorker::routed, this, &CoMapsEngine::onRoute);
    connect(m_worker, &CoMapsWorker::searched, this, &CoMapsEngine::onSearch);
    m_thread.setObjectName(QStringLiteral("CoMaps"));
    m_thread.start(QThread::LowPriority);
    if (!prepareError.isEmpty()) {
        // The core is never loaded: offline maps stay unavailable (ready is
        // false, error says why; the worker answers without a core), and the
        // rest of the app works with the online services.
        qWarning("%s", qPrintable(prepareError));
        m_error = prepareError;
        return;
    }
    QMetaObject::invokeMethod(m_worker, "load", Qt::QueuedConnection);
}

QString CoMapsEngine::prepare(const QString &dataDir,
                              const QString &mapsDir,
                              const QString &configDir)
{
    static bool done = false;
    static QString result;
    if (done)
        return result;
    done = true;
    QDir().mkpath(mapsDir);
    QDir().mkpath(configDir);
    std::string error;
    // CoMaps wants a trailing slash on its directories.
    if (!Core::PrepareEnvironment(QDir(dataDir).absolutePath().toStdString() + "/",
                                  QDir(mapsDir).absolutePath().toStdString() + "/",
                                  QDir(configDir).absolutePath().toStdString(),
                                  error))
        result = QString::fromStdString(error);
    return result;
}

CoMapsEngine::~CoMapsEngine()
{
    m_thread.quit();
    m_thread.wait();
}

int CoMapsEngine::route(const QVariantList &waypoints, const QVariantMap &opts)
{
    int id = m_nextId++;
    QMetaObject::invokeMethod(m_worker,
                              "route",
                              Qt::QueuedConnection,
                              Q_ARG(int, id),
                              Q_ARG(QVariantList, waypoints),
                              Q_ARG(QVariantMap, opts));
    return id;
}

int CoMapsEngine::search(const QString &query, const QVariantMap &opts)
{
    int id = m_nextId++;
    QMetaObject::invokeMethod(m_worker,
                              "search",
                              Qt::QueuedConnection,
                              Q_ARG(int, id),
                              Q_ARG(QString, query),
                              Q_ARG(QVariantMap, opts));
    return id;
}

void CoMapsEngine::cancel(int id)
{
    m_cancelled.insert(id);
    m_worker->cancel(id);
}

void CoMapsEngine::reloadMaps()
{
    QMetaObject::invokeMethod(m_worker, "reload", Qt::QueuedConnection);
}

void CoMapsEngine::onLoaded(const QString &error, const QVariantList &maps)
{
    m_error = error;
    m_ready = error.isEmpty();
    m_maps = maps;
    emit readyChanged();
    emit mapsChanged();
}

void CoMapsEngine::onMaps(const QVariantList &maps)
{
    m_maps = maps;
    emit mapsChanged();
}

void CoMapsEngine::onRoute(int id, const QVariant &route, const QString &error)
{
    if (m_cancelled.remove(id))
        return;
    if (error.isEmpty())
        emit routeFinished(id, route);
    else
        emit failed(id, error);
}

void CoMapsEngine::onSearch(int id, const QVariant &places, bool cancelled)
{
    if (m_cancelled.remove(id) || cancelled)
        return;
    if (!places.isValid())
        emit failed(id, m_error.isEmpty() ? QStringLiteral("CoMaps data did not load") : m_error);
    else
        emit searchFinished(id, places);
}

#include "comapsengine.moc"
