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

#include "licences.h"
#include "networkfactory.h"
#include "speech.h"
#include "voices/voicedownloader.h"

#include <QFile>
#include <QTemporaryDir>

class FakeSpeech : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(QString engine READ engine CONSTANT)
    Q_PROPERTY(QString language MEMBER m_language)
    Q_PROPERTY(QString voiceDir READ voiceDir CONSTANT)
    Q_PROPERTY(bool piperVoices READ piperVoices CONSTANT)
public:
    bool available() const { return false; }
    QString engine() const { return QString(); }
    QString voiceDir() const { return QStringLiteral("/tmp/voices"); }
    bool piperVoices() const { return true; }
public Q_SLOTS:
    void say(const QString &) {}
    void stop() {}
    void rescan() {}
private:
    QString m_language;
};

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

// CoMapsEngine and MapDownloader (src/comaps/), with their properties and
// methods, so the CONFIG+=comaps pages load with something in them.
class FakeCoMapsEngine : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(QString error READ error NOTIFY readyChanged)
    Q_PROPERTY(QVariantList maps READ maps NOTIFY mapsChanged)
    Q_PROPERTY(QString mapsDir READ mapsDir CONSTANT)
    Q_PROPERTY(QString dataDir READ mapsDir CONSTANT)
public:
    bool ready() const { return true; }
    QString error() const { return QString(); }
    QString mapsDir() const { return QStringLiteral("/tmp"); }
    QVariantList maps() const
    {
        QVariantMap m;
        m.insert(QStringLiteral("name"), QStringLiteral("Finland_Southern Finland_Helsinki"));
        m.insert(QStringLiteral("version"), 250101);
        m.insert(QStringLiteral("size"), 138719199);
        return QVariantList() << m;
    }
    Q_INVOKABLE int route(const QVariantList &, const QVariantMap &) { return 1; }
    Q_INVOKABLE int search(const QString &, const QVariantMap &) { return 1; }
    Q_INVOKABLE void cancel(int) {}
    Q_INVOKABLE void reloadMaps() {}
Q_SIGNALS:
    void readyChanged();
    void mapsChanged();
    void routeFinished(int id, const QVariant &route);
    void searchFinished(int id, const QVariant &places);
    void failed(int id, const QString &message);
};

class FakeMapDownloader : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList catalogue READ catalogue CONSTANT)
    Q_PROPERTY(QString mapSeries READ mapSeries CONSTANT)
    Q_PROPERTY(qint64 dataVersion READ dataVersion CONSTANT)
    Q_PROPERTY(QStringList servers MEMBER m_servers NOTIFY serversChanged)
    Q_PROPERTY(QString current READ current NOTIFY stateChanged)
    Q_PROPERTY(QStringList queue READ queue NOTIFY stateChanged)
    Q_PROPERTY(qint64 received READ received NOTIFY progressChanged)
    Q_PROPERTY(qint64 total READ total NOTIFY progressChanged)
public:
    QVariantList catalogue() const
    {
        QVariantList l;
        const char *ids[] = { "Andorra", "Finland_Southern Finland_Helsinki", "Finland_Northern Finland" };
        for (const char *id : ids) {
            QVariantMap m;
            m.insert(QStringLiteral("id"), QString::fromLatin1(id));
            m.insert(QStringLiteral("name"), QString::fromLatin1(id));
            m.insert(QStringLiteral("group"), QString::fromLatin1(id).section(QLatin1Char('_'), 0, 0));
            m.insert(QStringLiteral("size"), 5304841);
            l << m;
        }
        return l;
    }
    QString mapSeries() const { return QStringLiteral("2026.10.27"); }
    qint64 dataVersion() const { return 261105; }
    QString current() const { return QStringLiteral("Finland_Northern Finland"); }
    QStringList queue() const { return QStringList() << QStringLiteral("Andorra"); }
    qint64 received() const { return 1000000; }
    qint64 total() const { return 5304841; }
    Q_INVOKABLE QString urlFor(const QString &id, int = 0) const { return id; }
    Q_INVOKABLE QString nameOf(const QString &id) const { return id; }
    Q_INVOKABLE qint64 sizeOf(const QString &) const { return 5304841; }
    Q_INVOKABLE void download(const QString &) {}
    Q_INVOKABLE void cancel(const QString &) {}
    Q_INVOKABLE bool remove(const QString &) { return true; }
    QStringList m_servers;
Q_SIGNALS:
    void serversChanged();
    void stateChanged();
    void progressChanged();
    void mapsChanged();
    void finished(const QString &id);
    void failed(const QString &id, const QString &message);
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
    // The Harbour voices build before a voice is downloaded: nothing speaks,
    // but voices can be downloaded (Settings shows the Voices entry).
    FakeSpeech speech;
    // The voices page with a catalogue (cached, no network): one voice
    // installed, one not. Shown only when Speech.piperVoices, so the page is
    // loaded directly below.
    QTemporaryDir voiceTmp;
    {
        QDir().mkpath(voiceTmp.path() + QStringLiteral("/cache"));
        QDir().mkpath(voiceTmp.path() + QStringLiteral("/voices"));
        QFile cat(voiceTmp.path() + QStringLiteral("/cache/voices.json"));
        cat.open(QIODevice::WriteOnly);
        cat.write("{\"en_US-amy-medium\":{\"name\":\"amy\",\"quality\":\"medium\",\"num_speakers\":1,"
                  "\"language\":{\"family\":\"en\",\"region\":\"US\",\"country_english\":\"United States\"},"
                  "\"files\":{\"a/en_US-amy-medium.onnx\":{\"size_bytes\":63000000,\"md5_digest\":\"x\"},"
                  "\"a/en_US-amy-medium.onnx.json\":{\"size_bytes\":5000,\"md5_digest\":\"x\"}}},"
                  "\"en_GB-vctk-medium\":{\"name\":\"vctk\",\"quality\":\"medium\",\"num_speakers\":109,"
                  "\"language\":{\"family\":\"en\",\"region\":\"GB\",\"country_english\":\"Great Britain\"},"
                  "\"files\":{\"b/en_GB-vctk-medium.onnx\":{\"size_bytes\":77000000,\"md5_digest\":\"x\"},"
                  "\"b/en_GB-vctk-medium.onnx.json\":{\"size_bytes\":5000,\"md5_digest\":\"x\"}}}}");
        cat.close();
        QFile(voiceTmp.path() + QStringLiteral("/voices/en_GB-vctk-medium.onnx")).open(QIODevice::WriteOnly);
        QFile(voiceTmp.path() + QStringLiteral("/voices/en_GB-vctk-medium.onnx.json")).open(QIODevice::WriteOnly);
        QFile card(VoiceDownloader::modelCardPath(voiceTmp.path() + QStringLiteral("/voices"), QStringLiteral("en_GB-vctk-medium")));
        card.open(QIODevice::WriteOnly);
        card.write("# Model card for vctk (medium)\n\n* License: CC BY 4.0\n");
    }
    // The Licences page as in the voices build: the app's licence plus one
    // GPL component, so the source-availability text is shown too.
    QTemporaryDir shareTmp;
    {
        QDir().mkpath(shareTmp.path() + QStringLiteral("/licenses"));
        QFile::copy(QStringLiteral(APP_DIR "/LICENSE"), shareTmp.path() + QStringLiteral("/LICENSE"));
        QFile tsv(shareTmp.path() + QStringLiteral("/licenses/components.tsv"));
        tsv.open(QIODevice::WriteOnly);
        tsv.write("espeak-ng\tGPL-3.0-or-later\tphonemes\thttps://github.com/espeak-ng/espeak-ng abc\n");
        tsv.close();
        QFile copying(shareTmp.path() + QStringLiteral("/licenses/espeak-ng-COPYING.txt"));
        copying.open(QIODevice::WriteOnly);
        copying.write("GNU GENERAL PUBLIC LICENSE\n");
    }
    Licences licences(shareTmp.path());
    VoiceDownloader voices(voiceTmp.path() + QStringLiteral("/voices"), voiceTmp.path() + QStringLiteral("/cache"), "test");
    voices.setLanguage(QStringLiteral("en_US"));
    engine.rootContext()->setContextProperty(QStringLiteral("pageStack"), &pageStack);
    engine.rootContext()->setContextProperty(QStringLiteral("AppService"), &service);
    engine.rootContext()->setContextProperty(QStringLiteral("Speech"), &speech);
    engine.rootContext()->setContextProperty(QStringLiteral("voiceDownloader"), &voices);
    engine.rootContext()->setContextProperty(QStringLiteral("Licences"), &licences);
    engine.rootContext()->setContextProperty(QStringLiteral("appVersion"), QStringLiteral("test"));
    engine.rootContext()->setContextProperty(QStringLiteral("chumBuild"), false);
    engine.rootContext()->setContextProperty(QStringLiteral("vectorMapsAvailable"), false);
    FakeCoMapsEngine comaps;
    FakeMapDownloader downloader;
    engine.rootContext()->setContextProperty(QStringLiteral("comapsEngine"), &comaps);
    engine.rootContext()->setContextProperty(QStringLiteral("mapDownloader"), &downloader);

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
