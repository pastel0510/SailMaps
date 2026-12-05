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
#include "networkfactory.h"
#include "speech.h"

#include <QFile>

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

    Speech *speech = new Speech(app.data());

    QQmlContext *ctx = view->rootContext();
    ctx->setContextProperty(QStringLiteral("AppService"), service);
    ctx->setContextProperty(QStringLiteral("Speech"), speech);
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

    view->setSource(SailfishApp::pathToMainQml());
    view->show();

    for (const QString &a : args)
        service->openUrl(a);

    return app->exec();
}
