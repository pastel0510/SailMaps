/*
 * Run the real app QML with the REAL Sailfish Silica, in the SDK's i486
 * target, and take screenshots. Built and run by test/silica-run/run.sh
 * inside the Sailfish SDK docker image; not part of run-tests.sh.
 *
 *   silicarun <harbour-sailmaps.qml> <steps.json> <outdir>
 *
 * steps.json is a list of steps, run in order:
 *   {"wait": ms}                    let the UI settle
 *   {"eval": "js"}                  evaluate in the root ApplicationWindow's
 *                                   context (its ids and imports, Backend too)
 *   {"shot": "name"}                save <outdir>/<name>.png
 * Every QML warning is printed; the exit code is the number of warnings that
 * are not on the ignore list (see run.sh), so new ones fail the run.
 */
#include <QColor>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickView>
#include <QTimer>
#include <QUrl>
#include <cstdio>
#include <functional>
#include <sailfishapp.h>

#include "appinfo.h"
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

static int g_warnings = 0;
static QStringList g_ignore;
static void handler(QtMsgType type, const QMessageLogContext &, const QString &msg)
{
    std::fprintf(stderr, "%s\n", qPrintable(msg));
    if (type == QtDebugMsg || type == QtInfoMsg)
        return;
    for (const QString &i : g_ignore)
        if (msg.contains(i))
            return;
    ++g_warnings;
}

int main(int argc, char *argv[])
{
    if (argc < 4) {
        std::fprintf(stderr, "usage: silicarun <main.qml> <steps.json> <outdir>\n");
        return 2;
    }
    const QString ign = QString::fromLocal8Bit(qgetenv("SILICARUN_IGNORE"));
    if (!ign.isEmpty())
        g_ignore = ign.split(QLatin1Char('|'));
    qInstallMessageHandler(handler);

    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    app->setOrganizationName(QStringLiteral("org.sailmaps.silicarun"));
    app->setApplicationName(QStringLiteral(SAILMAPS_APP));

    QFile f(QString::fromLocal8Bit(argv[2]));
    if (!f.open(QIODevice::ReadOnly)) {
        std::fprintf(stderr, "cannot read %s\n", argv[2]);
        return 2;
    }
    const QJsonArray steps = QJsonDocument::fromJson(f.readAll()).array();
    const QString outdir = QString::fromLocal8Bit(argv[3]);

    QScopedPointer<QQuickView> view(SailfishApp::createView());
    static MapsNetworkAccessManagerFactory nam(QStringLiteral("/tmp/silicarun-cache"));
    view->engine()->setNetworkAccessManagerFactory(&nam);
    FakeAppService service;
    Speech speech;
    QQmlContext *ctx = view->rootContext();
    ctx->setContextProperty(QStringLiteral("AppService"), &service);
    ctx->setContextProperty(QStringLiteral("Speech"), &speech);
    ctx->setContextProperty(QStringLiteral("appVersion"), QStringLiteral(SAILMAPS_VERSION));
    ctx->setContextProperty(QStringLiteral("chumBuild"), false);
    // On a phone, Silica pages are transparent over the ambience wallpaper,
    // which lipstick draws; there is none here, so stand in a dark one.
    view->setColor(QColor(QStringLiteral("#1b2a33")));
    view->setSource(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
    if (!view->rootObject())
        return 2;
    view->show();

    int i = 0;
    int failures = 0;
    std::function<void()> next = [&]() {
        if (i >= steps.size()) {
            std::fprintf(stderr, "silicarun: %d step(s), %d failed, %d warning(s)\n",
                         int(steps.size()), failures, g_warnings);
            app->exit(failures + g_warnings);
            return;
        }
        const QJsonObject s = steps.at(i++).toObject();
        int wait = 0;
        if (s.contains(QStringLiteral("eval"))) {
            const QString js = s.value(QStringLiteral("eval")).toString();
            QQmlExpression e(qmlContext(view->rootObject()), view->rootObject(), js);
            const QVariant r = e.evaluate();
            if (e.hasError()) {
                std::fprintf(stderr, "FAIL eval: %s\n  %s\n", qPrintable(js), qPrintable(e.error().toString()));
                ++failures;
            } else if (r.isValid() && r.type() == QVariant::Bool && !r.toBool()) {
                std::fprintf(stderr, "FAIL check: %s\n", qPrintable(js));
                ++failures;
            } else {
                std::fprintf(stderr, "ok   %s\n", qPrintable(js.left(100)));
            }
        } else if (s.contains(QStringLiteral("shot"))) {
            const QString path = outdir + QLatin1Char('/') + s.value(QStringLiteral("shot")).toString() + QStringLiteral(".png");
            const bool ok = view->grabWindow().save(path);
            std::fprintf(stderr, "%s %s\n", ok ? "shot" : "FAIL shot", qPrintable(path));
            if (!ok) ++failures;
        } else if (s.contains(QStringLiteral("wait"))) {
            wait = s.value(QStringLiteral("wait")).toInt();
        }
        QTimer::singleShot(wait, next);
    };
    QTimer::singleShot(1500, next);
    return app->exec();
}

#include "silicarun.moc"
