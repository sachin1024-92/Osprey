// Changed in Osprey, a fork of KytyPS5, in December 2026. The git history lists each change.
#include "launcherTheme.h"

#include <QApplication>
#include <QColor>
#include <QEvent>
#include <QFile>
#include <QObject>
#include <QPalette>
#include <QStyle>
#include <QStyleFactory>
#include <QStyleHints>
#include <QTimer>

namespace {

class PaletteChangeFilter final: public QObject {
public:
	explicit PaletteChangeFilter(QApplication& application)
	    : QObject(&application), m_application(application) {}

protected:
	bool eventFilter(QObject* watched, QEvent* event) override {
		if (event->type() == QEvent::ApplicationPaletteChange && !m_refresh_pending) {
			m_refresh_pending = true;
			QTimer::singleShot(0, &m_application, [this] {
				m_application.setStyleSheet(m_application.styleSheet());
				m_refresh_pending = false;
			});
		}

		return QObject::eventFilter(watched, event);
	}

private:
	QApplication& m_application;
	bool          m_refresh_pending = false;
};

} // namespace

namespace {

QString g_platform_style;
QString g_base_sheet;
QString g_osprey_sheet;
bool    g_osprey = false;

QString ReadSheet(const QString& resource) {
	QFile file(resource);
	return file.open(QIODevice::ReadOnly | QIODevice::Text) ? QString::fromUtf8(file.readAll())
	                                                        : QString();
}

// Osprey's palette, so widgets the stylesheet does not cover (dialogs, menus, tables) match it.
QPalette OspreyPalette() {
	QPalette   palette;
	const auto set = [&palette](QPalette::ColorRole role, const char* color) {
		palette.setColor(role, QColor::fromString(QLatin1StringView(color)));
	};
	set(QPalette::Window, "#0B0F14");
	set(QPalette::WindowText, "#E6EDF3");
	set(QPalette::Base, "#111821");
	set(QPalette::AlternateBase, "#141C26");
	set(QPalette::ToolTipBase, "#18212C");
	set(QPalette::ToolTipText, "#E6EDF3");
	set(QPalette::PlaceholderText, "#6F7D8C");
	set(QPalette::Text, "#E6EDF3");
	set(QPalette::Button, "#18212C");
	set(QPalette::ButtonText, "#E6EDF3");
	set(QPalette::BrightText, "#FFFFFF");
	set(QPalette::Light, "#33445A");
	set(QPalette::Midlight, "#2B394B");
	set(QPalette::Mid, "#243040");
	set(QPalette::Dark, "#070A0E");
	set(QPalette::Shadow, "#000000");
	set(QPalette::Highlight, "#38BDF8");
	set(QPalette::HighlightedText, "#0B0F14");
	set(QPalette::Link, "#38BDF8");
	set(QPalette::LinkVisited, "#7C5CFF");
	for (const auto role: {QPalette::WindowText, QPalette::Text, QPalette::ButtonText}) {
		palette.setColor(QPalette::Disabled, role, QColor(0x5b6878));
	}
	return palette;
}

} // namespace

namespace LauncherTheme {

void Initialize(QApplication& application) {
	g_platform_style = application.style()->name();
	g_base_sheet     = ReadSheet(QStringLiteral(":/styles/launcher.qss"));
	g_osprey_sheet   = ReadSheet(QStringLiteral(":/styles/osprey.qss"));
	application.setStyleSheet(g_base_sheet);
	application.installEventFilter(new PaletteChangeFilter(application));
}

void Apply(int theme) {
	auto* application = qobject_cast<QApplication*>(QApplication::instance());
	if (application == nullptr) {
		return;
	}
	g_osprey = theme == Osprey;
	if (g_osprey) {
		// Fusion draws every control from the palette, so the dark look is the same on every
		// Windows version and colour scheme.
		QApplication::styleHints()->setColorScheme(Qt::ColorScheme::Dark);
		QApplication::setStyle(QStyleFactory::create(QStringLiteral("Fusion")));
		QApplication::setPalette(OspreyPalette());
		application->setStyleSheet(g_base_sheet + g_osprey_sheet);
		return;
	}
	auto scheme = Qt::ColorScheme::Unknown;
	if (theme == Dark) {
		scheme = Qt::ColorScheme::Dark;
	} else if (theme == Light) {
		scheme = Qt::ColorScheme::Light;
	}
	if (auto* style = QStyleFactory::create(g_platform_style); style != nullptr) {
		QApplication::setStyle(style);
	}
	// An empty palette hands the colours back to the platform and its colour scheme.
	QApplication::setPalette(QPalette());
	QApplication::styleHints()->setColorScheme(scheme);
	application->setStyleSheet(g_base_sheet);
}

bool IsOsprey() {
	return g_osprey;
}

} // namespace LauncherTheme
