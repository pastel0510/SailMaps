/*
 * CoMapsEngine: CoMaps' offline routing and search for QML.
 *
 * Exposed as the context property `CoMaps` when the app is built with
 * CONFIG+=comaps (else that property is null). qml/api/CoMaps.js turns its
 * answers into the Providers.md shapes. All CoMaps work runs on one worker
 * thread, so the UI never waits on it; results arrive as signals carrying
 * the request id that route()/search() returned.
 */
#ifndef SAILMAPS_COMAPSENGINE_H
#define SAILMAPS_COMAPSENGINE_H

#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QThread>
#include <QVariant>

class CoMapsWorker;

class CoMapsEngine : public QObject
{
    Q_OBJECT
    // True once the data files have loaded (maps may still be none).
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    // Why loading failed, or "".
    Q_PROPERTY(QString error READ error NOTIFY readyChanged)
    // Installed maps: [{name, version, south, west, north, east, size}].
    Q_PROPERTY(QVariantList maps READ maps NOTIFY mapsChanged)
    // Where .mwm files go; the map downloader writes here.
    Q_PROPERTY(QString mapsDir READ mapsDir CONSTANT)
    Q_PROPERTY(QString dataDir READ dataDir CONSTANT)

public:
    // dataDir: CoMaps' read-only data files; mapsDir: the .mwm maps;
    // configDir: somewhere CoMaps may keep its settings.
    CoMapsEngine(const QString &dataDir,
                 const QString &mapsDir,
                 const QString &configDir,
                 QObject *parent = nullptr);
    // Sets up CoMaps' environment; main() calls it first thing, before Qt
    // starts other threads (it calls setenv). The constructor calls it if
    // nobody did. Returns an error message, empty on success.
    static QString prepare(const QString &dataDir, const QString &mapsDir, const QString &configDir);
    ~CoMapsEngine();

    bool ready() const { return m_ready; }
    QString error() const { return m_error; }
    QVariantList maps() const { return m_maps; }
    QString mapsDir() const { return m_mapsDir; }
    QString dataDir() const { return m_dataDir; }

    // waypoints: [{lat, lon, heading?}]; opts: {profile, lang}.
    // Answers with routeFinished or failed.
    Q_INVOKABLE int route(const QVariantList &waypoints, const QVariantMap &opts);
    // opts: {near: {lat, lon}, limit, lang}. Answers with searchFinished or failed.
    Q_INVOKABLE int search(const QString &query, const QVariantMap &opts);
    // Stops a request; it then answers nothing.
    Q_INVOKABLE void cancel(int id);
    // Re-scans mapsDir (after a download or a delete).
    Q_INVOKABLE void reloadMaps();

signals:
    void readyChanged();
    void mapsChanged();
    // route: {points: [{lat, lon}], length, duration, maneuvers: [...], timeAt: [...]}
    void routeFinished(int id, const QVariant &route);
    // places: [{id, name, label, lat, lon, category}]
    void searchFinished(int id, const QVariant &places);
    void failed(int id, const QString &message);

private slots:
    void onLoaded(const QString &error, const QVariantList &maps);
    void onMaps(const QVariantList &maps);
    void onRoute(int id, const QVariant &route, const QString &error);
    void onSearch(int id, const QVariant &places, bool cancelled);

private:
    QString m_dataDir, m_mapsDir;
    bool m_ready = false;
    QString m_error;
    QVariantList m_maps;
    int m_nextId = 1;
    QSet<int> m_cancelled;
    QThread m_thread;
    CoMapsWorker *m_worker;
};

#endif
