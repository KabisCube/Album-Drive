// Whether Android slides the window up to keep a focused text field clear of the on-screen keyboard (the soft input
// mode's adjustPan). As no mode is named in the manifest, Qt picks one each time it shows the keyboard; the
// right-click menu turns the slide off after that once the keyboard is over it, as the menu itself keeps above the
// keyboard (ContextMenu.roomBottom). The other fields (the metadata editor's, the pickers') get Qt's pick as before.
#pragma once

#include <QObject>

class KeyboardPan : public QObject
{
	Q_OBJECT

public:
	using QObject::QObject;
	// No effect off Android.
	Q_INVOKABLE void setWindowPans(bool pans) const;
};
