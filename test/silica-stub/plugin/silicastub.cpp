#include "silicastub.h"

static QObject *screenProvider(QQmlEngine *, QJSEngine *)
{
    return new ScreenStub;
}

void SilicaStubPlugin::registerTypes(const char *uri)
{
    const char *msg = "stub: not instantiable";
    qmlRegisterUncreatableType<EnterKey>(uri, 1, 0, "EnterKey", QString::fromLatin1(msg));
    qmlRegisterUncreatableType<Orientation>(uri, 1, 0, "Orientation", QString::fromLatin1(msg));
    qmlRegisterUncreatableType<PageStatus>(uri, 1, 0, "PageStatus", QString::fromLatin1(msg));
    qmlRegisterUncreatableType<TruncationMode>(uri, 1, 0, "TruncationMode", QString::fromLatin1(msg));
    qmlRegisterUncreatableType<BusyIndicatorSize>(uri, 1, 0, "BusyIndicatorSize", QString::fromLatin1(msg));
    qmlRegisterUncreatableType<DialogResult>(uri, 1, 0, "DialogResult", QString::fromLatin1(msg));
    qmlRegisterSingletonType<ScreenStub>(uri, 1, 0, "Screen", screenProvider);
}
