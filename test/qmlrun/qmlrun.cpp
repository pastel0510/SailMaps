/*
 * Run one QML test file with SailMaps' context properties installed (the
 * `qml` tool cannot set them): the REAL network factory from src/ (so the
 * mock server sees the real User-Agent and caching), a not-Chum Speech, a
 * recording AppService. Exits with the code the QML passes to Qt.exit().
 *
 *   qmlrun <file.qml> [importPath ...]
 */
#include <QDir>
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QUrl>
#include <cstdio>

#include "networkfactory.h"
#include "speech.h"

class FakeAppService : public QObject
{
    Q_OBJECT
Q_SIGNALS:
    void pageRequested(const QString &page, const QString &arg);
    void urlRequested(const QString &url);
    void raiseRequested();
};

/*! Lets a test switch the network factory to offline mode. */
class NetControl : public QObject
{
    Q_OBJECT
public:
    Q_INVOKABLE void setOffline(bool off) { MapsNetworkAccessManager::setForceOffline(off); }
};

int main(int argc, char *argv[])
{
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    app.setOrganizationName(QStringLiteral("org.sailmaps.test"));
    app.setApplicationName(QStringLiteral("SailMaps"));
    if (argc < 2) {
        std::fprintf(stderr, "usage: qmlrun <file.qml> [importPath ...]\n");
        return 2;
    }
    QQmlEngine engine;
    QObject::connect(&engine, &QQmlEngine::exit, &app, &QCoreApplication::exit);
    QObject::connect(&engine, &QQmlEngine::quit, &app, &QCoreApplication::quit);
    for (int i = 2; i < argc; ++i)
        engine.addImportPath(QString::fromLocal8Bit(argv[i]));

    const QString cache = QDir::tempPath() + QStringLiteral("/sailmaps-qmlrun-cache");
    QDir(cache).removeRecursively();
    MapsNetworkAccessManagerFactory nam(cache);
    engine.setNetworkAccessManagerFactory(&nam);
    FakeAppService service;
    Speech speech;
    NetControl net;
    engine.rootContext()->setContextProperty(QStringLiteral("AppService"), &service);
    engine.rootContext()->setContextProperty(QStringLiteral("Speech"), &speech);
    engine.rootContext()->setContextProperty(QStringLiteral("NetControl"), &net);
    engine.rootContext()->setContextProperty(QStringLiteral("appVersion"), QStringLiteral("test"));
    engine.rootContext()->setContextProperty(QStringLiteral("chumBuild"), false);
    // QMLRUN_VECTOR=1: as a Chum build with the MapLibre plugin (stubbed).
    engine.rootContext()->setContextProperty(QStringLiteral("vectorMapsAvailable"),
                                             qgetenv("QMLRUN_VECTOR") == "1");

    QQmlComponent component(&engine, QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
    if (component.isError()) {
        for (const QQmlError &e : component.errors())
            std::fprintf(stderr, "%s\n", qPrintable(e.toString()));
        return 2;
    }
    QObject *root = component.create();
    if (!root) {
        std::fprintf(stderr, "failed to create root object\n");
        return 2;
    }
    const int rc = app.exec();
    delete root;
    return rc;
}

#include "qmlrun.moc"
