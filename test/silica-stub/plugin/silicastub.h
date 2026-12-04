/*
 * The parts of the Silica stub that cannot be written in QML:
 *   - EnterKey, an *attached* property (attached types must come from C++)
 *   - Screen, a singleton whose enum values start with a capital letter
 *     (QML forbids properties beginning with an upper-case letter)
 *   - the enum namespaces Orientation / PageStatus / TruncationMode /
 *     BusyIndicatorSize / DialogResult
 *
 * This exists only so the app's pages can be instantiated off-device to catch
 * QML *runtime* errors. It is not a Silica implementation.
 */
#ifndef SILICASTUB_H
#define SILICASTUB_H

#include <QObject>
#include <QRect>
#include <QUrl>
#include <QtQml>

class EnterKeyAttached : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QUrl iconSource READ iconSource WRITE setIconSource NOTIFY iconSourceChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool highlighted READ highlighted WRITE setHighlighted NOTIFY highlightedChanged)
    Q_PROPERTY(QString text READ text WRITE setText NOTIFY textChanged)
public:
    explicit EnterKeyAttached(QObject *parent = nullptr) : QObject(parent) {}
    QUrl iconSource() const { return m_iconSource; }
    void setIconSource(const QUrl &v) { m_iconSource = v; emit iconSourceChanged(); }
    bool enabled() const { return m_enabled; }
    void setEnabled(bool v) { m_enabled = v; emit enabledChanged(); }
    bool highlighted() const { return m_highlighted; }
    void setHighlighted(bool v) { m_highlighted = v; emit highlightedChanged(); }
    QString text() const { return m_text; }
    void setText(const QString &v) { m_text = v; emit textChanged(); }
Q_SIGNALS:
    void clicked();
    void iconSourceChanged();
    void enabledChanged();
    void highlightedChanged();
    void textChanged();
private:
    QUrl m_iconSource;
    QString m_text;
    bool m_enabled = true;
    bool m_highlighted = false;
};

class EnterKey : public QObject
{
    Q_OBJECT
public:
    explicit EnterKey(QObject *parent = nullptr) : QObject(parent) {}
    static EnterKeyAttached *qmlAttachedProperties(QObject *object)
    {
        return new EnterKeyAttached(object);
    }
};
QML_DECLARE_TYPEINFO(EnterKey, QML_HAS_ATTACHED_PROPERTIES)

class ScreenStub : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int width READ width CONSTANT)
    Q_PROPERTY(int height READ height CONSTANT)
    Q_PROPERTY(qreal devicePixelRatio READ devicePixelRatio CONSTANT)
    Q_PROPERTY(int sizeCategory READ sizeCategory CONSTANT)
    // Real Silica exposes this as a rect (x, y, width, height), not an int.
    Q_PROPERTY(QRect topCutout READ topCutout CONSTANT)
public:
    enum SizeCategory { Small, Medium, Large, ExtraLarge };
    Q_ENUM(SizeCategory)
    explicit ScreenStub(QObject *parent = nullptr) : QObject(parent) {}
    // Jolla Phone (2026): 1080x2400.
    int width() const { return 1080; }
    int height() const { return 2400; }
    qreal devicePixelRatio() const { return 2.0; }
    int sizeCategory() const { return Medium; }
    // Jolla Phone has a front-camera cutout; give the tests a non-zero one so
    // the inset path is actually exercised rather than silently multiplied by 0.
    QRect topCutout() const { return QRect(468, 0, 144, 72); }
};

class Orientation : public QObject
{
    Q_OBJECT
public:
    enum Orientations {
        None = 0, Portrait = 1, Landscape = 2,
        PortraitInverted = 4, LandscapeInverted = 8,
        PortraitMask = Portrait | PortraitInverted,
        LandscapeMask = Landscape | LandscapeInverted,
        All = PortraitMask | LandscapeMask
    };
    Q_ENUM(Orientations)
};

class PageStatus : public QObject
{
    Q_OBJECT
public:
    enum Status { Inactive, Activating, Active, Deactivating };
    Q_ENUM(Status)
};

class TruncationMode : public QObject
{
    Q_OBJECT
public:
    enum Mode { None, Elide, Fade };
    Q_ENUM(Mode)
};

class BusyIndicatorSize : public QObject
{
    Q_OBJECT
public:
    enum Size { ExtraSmall, Small, Medium, Large };
    Q_ENUM(Size)
};

class DialogResult : public QObject
{
    Q_OBJECT
public:
    enum Result { Rejected, Accepted };
    Q_ENUM(Result)
};

class SilicaStubPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override;
};

#endif
