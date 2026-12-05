/*
 * Instantiate every page, component and the cover of SailMaps in a real QML
 * engine and report runtime errors (adapted from NzbSail's pageload).
 *
 * WHAT THIS PROVES: each file's QML and JavaScript actually runs: property
 * references resolve, bindings evaluate without throwing, signal handler
 * names are real, imports and relative paths are correct, and the Backend
 * singleton starts (LocalStorage, PositionSource, KeepAlive).
 *
 * WHAT IT DOES NOT: that anything looks right. It runs against the Silica
 * stub in test/silica-stub; layout is only verifiable on a device.
 *
 *   pageload <repo-root>
 */
#include <QCoreApplication>
#include <QImage>
#include <QQuickImageProvider>
#include <QDir>
#include <QGuiApplication>
#include <QObject>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QStringList>
#include <QUrl>
#include <QVariant>
#include <QtGlobal>
#include <cstdio>

#include "networkfactory.h"
#include "speech.h"

static QStringList g_messages;

/*
 * Warnings that are artefacts of testing on desktop Qt 5.15 rather than defects
 * in the app. Each needs a justification, or this list becomes a way to hide
 * real problems.
 */
static bool isEnvironmentArtefact(const QString &msg)
{
    // Sailfish ships Qt 5.6, where `function onFoo() {}` inside Connections does
    // not exist yet — the implicit `onFoo:` form is the only correct syntax
    // there. Qt 5.15 deprecates it. "Fixing" this would break on-device.
    if (msg.contains(QLatin1String("Implicitly defined onFoo properties in Connections")))
        return true;
    // Desktop QtPositioning picks its serial NMEA plugin when no GPS exists
    // and says so; the phone uses its own positioning backend.
    if (msg.startsWith(QLatin1String("serialnmea:")))
        return true;
    return false;
}

/*! Silica's theme:// image provider does not exist off-device. */
class StubThemeImageProvider : public QQuickImageProvider
{
public:
    StubThemeImageProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &, QSize *size, const QSize &) override
    {
        QImage img(32, 32, QImage::Format_ARGB32);
        img.fill(Qt::transparent);
        if (size) *size = img.size();
        return img;
    }
};

static void collect(QtMsgType type, const QMessageLogContext &, const QString &msg)
{
    if ((type == QtWarningMsg || type == QtCriticalMsg || type == QtFatalMsg)
            && !isEnvironmentArtefact(msg))
        g_messages.append(msg);
}

/*! Stands in for the PageStack operation object animatorPush() returns. */
class PageOperation : public QObject
{
    Q_OBJECT
public:
    explicit PageOperation(QObject *parent = nullptr) : QObject(parent) {}
Q_SIGNALS:
    void pageCompleted(QObject *page);
};

/*! Stands in for the `pageStack` context property Silica injects. */
class FakePageStack : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int depth READ depth CONSTANT)
    Q_PROPERTY(bool busy READ busy CONSTANT)
    Q_PROPERTY(QObject *currentPage READ currentPage CONSTANT)
public:
    explicit FakePageStack(QObject *parent = nullptr) : QObject(parent) {}
    int depth() const { return 1; }
    bool busy() const { return false; }
    QObject *currentPage() const { return nullptr; }
    // Record what a page tried to navigate to, so a bad URL shows up.
    Q_INVOKABLE QObject *animatorPush(const QVariant &page,
                                      const QVariant & = QVariant(),
                                      const QVariant & = QVariant())
    { pushed.append(page.toString()); return new PageOperation(this); }
    Q_INVOKABLE QObject *push(const QVariant &page,
                              const QVariant & = QVariant(),
                              const QVariant & = QVariant())
    { pushed.append(page.toString()); return new PageOperation(this); }
    Q_INVOKABLE QObject *animatorReplace(const QVariant &page,
                                         const QVariant & = QVariant())
    { pushed.append(page.toString()); return new PageOperation(this); }
    Q_INVOKABLE void pop(const QVariant & = QVariant(), const QVariant & = QVariant()) {}
    Q_INVOKABLE void popAttached(const QVariant & = QVariant()) {}
    Q_INVOKABLE void navigateForward() {}
    Q_INVOKABLE void navigateBack() {}
    QStringList pushed;
};

class FakeAppService : public QObject
{
    Q_OBJECT
Q_SIGNALS:
    void pageRequested(const QString &page, const QString &arg);
    void urlRequested(const QString &url);
    void raiseRequested();
};

int main(int argc, char *argv[])
{
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    // LocalStorage derives its path from these, as on the device.
    app.setOrganizationName(QStringLiteral("org.sailmaps.test"));
    app.setApplicationName(QStringLiteral("SailMaps"));

    const QString root = argc > 1 ? QString::fromLocal8Bit(argv[1]) : QStringLiteral("../..");
    const QString qmlRoot = root + QStringLiteral("/harbour-sailmaps/qml");
    const QString stubRoot = root + QStringLiteral("/test/silica-stub");

    QQmlEngine engine;
    engine.addImportPath(stubRoot);
    engine.addImageProvider(QStringLiteral("theme"), new StubThemeImageProvider);
    // The real factory: every tile Image goes through it, as on the phone.
    MapsNetworkAccessManagerFactory nam(QDir::tempPath() + QStringLiteral("/sailmaps-pageload-cache"));
    engine.setNetworkAccessManagerFactory(&nam);

    FakePageStack pageStack;
    FakeAppService service;
    Speech speech;    // not a Chum build: available == false, as in Harbour
    engine.rootContext()->setContextProperty(QStringLiteral("pageStack"), &pageStack);
    engine.rootContext()->setContextProperty(QStringLiteral("AppService"), &service);
    engine.rootContext()->setContextProperty(QStringLiteral("Speech"), &speech);
    engine.rootContext()->setContextProperty(QStringLiteral("appVersion"), QStringLiteral("test"));
    engine.rootContext()->setContextProperty(QStringLiteral("chumBuild"), false);
    engine.rootContext()->setContextProperty(QStringLiteral("vectorMapsAvailable"), false);

    QStringList files;
    // chum/ too: its MapboxMap import resolves to the stub (silica-stub/).
    const QStringList dirs = { QStringLiteral("pages"), QStringLiteral("cover"),
                               QStringLiteral("components"), QStringLiteral("chum"), QString() };
    for (const QString &d : dirs) {
        QDir dir(d.isEmpty() ? qmlRoot : qmlRoot + QLatin1Char('/') + d);
        for (const QString &f : dir.entryList(QStringList() << QStringLiteral("*.qml"), QDir::Files, QDir::Name))
            files.append(dir.absoluteFilePath(f));
    }
    std::printf("Page instantiation — %d QML files (Silica stub)\n\n", files.size());

    int failures = 0;
    for (const QString &file : files) {
        g_messages.clear();
        qInstallMessageHandler(collect);
        QQmlComponent component(&engine, QUrl::fromLocalFile(file));
        QObject *obj = component.isReady() ? component.create() : nullptr;
        QCoreApplication::processEvents();
        QCoreApplication::processEvents();
        qInstallMessageHandler(nullptr);

        const QString name = QDir(qmlRoot).relativeFilePath(file);
        if (component.isError()) {
            ++failures;
            std::printf("  FAIL  %s\n", qPrintable(name));
            for (const QQmlError &e : component.errors())
                std::printf("          %s\n", qPrintable(e.toString()));
        } else if (!obj) {
            ++failures;
            std::printf("  FAIL  %s  -- create() returned null\n", qPrintable(name));
        } else if (!g_messages.isEmpty()) {
            ++failures;
            std::printf("  WARN  %s\n", qPrintable(name));
            for (const QString &m : g_messages)
                std::printf("          %s\n", qPrintable(m));
        } else {
            std::printf("  OK    %s\n", qPrintable(name));
        }
        delete obj;
    }
    std::printf("\n  %d of %d instantiated cleanly\n", int(files.size()) - failures, int(files.size()));
    return failures;
}

#include "pageload.moc"
