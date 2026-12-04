// Changed in Osprey, a fork of KytyPS5, in December 2026. The git history lists each change.
#include "mainDialog.h"
#include "launcherTheme.h"

#include <QApplication>
#include <QIcon>

int main(int argc, char* argv[]) {
	QApplication a(argc, argv);
	// Osprey's mark at every size the title bar, taskbar and Alt+Tab ask for.
	const QIcon art(QStringLiteral(":/icons/osprey.svg"));
	QIcon       icon;
	for (int size: {16, 24, 32, 48, 64, 128, 256}) {
		icon.addPixmap(art.pixmap(QSize(size, size), 1.0));
	}
	QApplication::setWindowIcon(icon);
	LauncherTheme::Initialize(a);

	MainDialog w;

	w.emit Start();

	w.show();

	return QApplication::exec();
}
