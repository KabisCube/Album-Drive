// Qt's QStyle::sliderPositionFromValue and sliderValueFromPosition (qtbase src/widgets/styles/qstyle.cpp), which the
// Python app's sliders place their knobs and read clicks with. Ported, with the same 32-bit unsigned arithmetic, so
// the app needs no Qt Widgets; app/tools/check_slider_math.py checks them against PySide's QStyle.
#pragma once

namespace sliders {

int positionFromValue(int minimum, int maximum, int value, int span, bool upsideDown = false);
int valueFromPosition(int minimum, int maximum, int position, int span, bool upsideDown = false);

}  // namespace sliders
