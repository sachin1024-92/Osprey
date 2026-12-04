// Changed in Osprey, a fork of KytyPS5, in December 2026. The git history lists each change.
#ifndef LAUNCHER_THEME_H
#define LAUNCHER_THEME_H

class QApplication;

namespace LauncherTheme {

// The theme combo box order. Osprey is the launcher's own dark look; the others follow the
// platform style with the system, dark or light colour scheme.
enum Theme { Osprey = 0, System = 1, Dark = 2, Light = 3 };

void Initialize(QApplication& application);
void Apply(int theme);
[[nodiscard]] bool IsOsprey();

} // namespace LauncherTheme

#endif // LAUNCHER_THEME_H
