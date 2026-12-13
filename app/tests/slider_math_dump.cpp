// Reads lines "position min max value span upsideDown" or "value min max position span upsideDown" from stdin and
// prints sliders::positionFromValue or valueFromPosition for each, one per line, for app/tools/check_slider_math.py.
#include "controls/slider_math.h"

#include <iostream>
#include <string>

int main()
{
	std::string question;
	long long minimum = 0, maximum = 0, input = 0, span = 0;
	int upsideDown = 0;
	while (std::cin >> question >> minimum >> maximum >> input >> span >> upsideDown) {
		if (question == "position")
			std::cout << sliders::positionFromValue(int(minimum), int(maximum), int(input), int(span), upsideDown != 0) << '\n';
		else
			std::cout << sliders::valueFromPosition(int(minimum), int(maximum), int(input), int(span), upsideDown != 0) << '\n';
	}
	return 0;
}
