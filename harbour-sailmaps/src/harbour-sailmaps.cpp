/*
 * SailMaps — entry point.
 *
 * SailfishApp::application()/createView() give the Silica-boosted
 * QGuiApplication and QQuickView. The rest installs what QML cannot provide
 * for itself: the network factory (User-Agent, tile cache), the D-Bus
 * service (single instance, geo: links from other apps) and speech.
 */
#include <QGuiApplication>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickView>
#include <QScopedPointer>

#include <sailfishapp.h>

#include "appinfo.h"
#include "dbusservice.h"
#include "licences.h"
#include "networkfactory.h"
#include "speech.h"
#include "voices/voicedownloader.h"

#include <QFile>
#include <QLocale>
#include <QStandardPaths>

#ifdef SAILMAPS_COMAPS
#include "comaps/comapsengine.h"
#include "comaps/mapdownloader.h"
#endif

int main(int argc, char *argv[])
{
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    // MUST equal OrganizationName/ApplicationName in the desktop file's
    // [X-Sailjail] section: Sailjail whitelists ~/.local/share/<org>/<app>
    // and ~/.cache/<org>/<app>, and LocalStorage and the tile cache derive
    // their paths from these. tools/check-desktop.py cross-checks them.
    app->setOrganizationName(QStringLiteral(SAILMAPS_ORG));
    app->setOrganizationDomain(QStringLiteral("sailmaps.org"));
    app->setApplicationName(QStringLiteral(SAILMAPS_APP));
    app->setApplicationVersion(QStringLiteral(SAILMAPS_VERSION));

#ifdef SAILMAPS_COMAPS
    // CoMaps' offline routing and search (CONFIG+=comaps). Its read-only
    // data is installed with the app; maps and its settings live in the
    // app's own Sailjail-writable directories. Prepared now, before D-Bus
    // and QML start threads of their own: it sets environment variables.
    QString comapsData = QString::fromLocal8Bit(qgetenv("SAILMAPS_COMAPS_DATA"));
    if (comapsData.isEmpty())
        comapsData = SailfishApp::pathTo(QStringLiteral("comaps")).toLocalFile();
    const QString mapsDir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)
                            + QStringLiteral("/maps");
    const QString comapsConfig = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    CoMapsEngine::prepare(comapsData, mapsDir, comapsConfig);
#endif

    // Single instance: a second launch (a geo: link tapped in the browser)
    // hands its arguments to the running SailMaps and exits.
    AppService *service = new AppService(app.data());
    QStringList args = app->arguments();
    args.removeFirst();
    if (!service->registerOrForward(args, /*deliverLocally=*/false))
        return 0;

    QScopedPointer<QQuickView> view(SailfishApp::createView());

    static MapsNetworkAccessManagerFactory namFactory;
    view->engine()->setNetworkAccessManagerFactory(&namFactory);

    // Piper voices: built in with CONFIG+=voices (espeak-ng-data installed
    // with the app), or a `piper` executable in the Chum build.
    QString espeakData = QString::fromLocal8Bit(qgetenv("SAILMAPS_ESPEAK_DATA"));
    if (espeakData.isEmpty())
        espeakData = SailfishApp::pathTo(QStringLiteral("espeak-ng-data")).toLocalFile();
    Speech *speech = new Speech(app.data(), QStringList(), QStringList(), espeakData);
    VoiceDownloader *voices = new VoiceDownloader(speech->voiceDir(),
                                                  QStandardPaths::writableLocation(
                                                      QStandardPaths::CacheLocation),
                                                  QByteArrayLiteral(SAILMAPS_USER_AGENT),
                                                  app.data());
    voices->setLanguage(QLocale().name());
    QObject::connect(voices, &VoiceDownloader::voicesChanged, speech, &Speech::rescan);

    QQmlContext *ctx = view->rootContext();
    ctx->setContextProperty(QStringLiteral("AppService"), service);
    ctx->setContextProperty(QStringLiteral("Speech"), speech);
    ctx->setContextProperty(QStringLiteral("voiceDownloader"), voices);
    ctx->setContextProperty(QStringLiteral("Licences"),
                            new Licences(SailfishApp::pathTo(QString()).toLocalFile(), app.data()));
#ifdef SAILMAPS_VOICES
    ctx->setContextProperty(QStringLiteral("builtInVoices"), true); // About credits
#else
    ctx->setContextProperty(QStringLiteral("builtInVoices"), false);
#endif
    ctx->setContextProperty(QStringLiteral("appVersion"), QStringLiteral(SAILMAPS_VERSION));
#ifdef SAILMAPS_CHUM
    ctx->setContextProperty(QStringLiteral("chumBuild"), true);
    // Vector maps need rinigus' MapLibre plugin (mapboxgl-qml in Chum); it
    // is optional, so look for it rather than failing to load the map.
    bool vectorMaps = false;
    for (const QString &dir : view->engine()->importPathList())
        vectorMaps = vectorMaps || QFile::exists(dir + QStringLiteral("/MapboxMap/qmldir"));
    ctx->setContextProperty(QStringLiteral("vectorMapsAvailable"), vectorMaps);
#else
    ctx->setContextProperty(QStringLiteral("chumBuild"), false);
    // Harbour: MapboxMap is not on the QML allowlist and qml/chum/ is not
    // packaged.
    ctx->setContextProperty(QStringLiteral("vectorMapsAvailable"), false);
#endif

#ifdef SAILMAPS_COMAPS
    CoMapsEngine *comaps = new CoMapsEngine(comapsData, mapsDir, comapsConfig, app.data());
    MapDownloader *downloader = new MapDownloader(comapsData,
                                                  mapsDir,
                                                  QLocale().name().left(2),
                                                  QByteArrayLiteral(SAILMAPS_USER_AGENT),
                                                  app.data());
    QObject::connect(downloader, &MapDownloader::mapsChanged, comaps, &CoMapsEngine::reloadMaps);
    ctx->setContextProperty(QStringLiteral("comapsEngine"), comaps);
    ctx->setContextProperty(QStringLiteral("mapDownloader"), downloader);
#else
    ctx->setContextProperty(QStringLiteral("comapsEngine"), static_cast<QObject *>(nullptr));
    ctx->setContextProperty(QStringLiteral("mapDownloader"), static_cast<QObject *>(nullptr));
#endif

    view->setSource(SailfishApp::pathToMainQml());
    view->show();

    for (const QString &a : args)
        service->openUrl(a);

    return app->exec();
}
