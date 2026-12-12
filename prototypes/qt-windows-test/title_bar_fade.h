#pragma once

#include <QDir>
#include <QStringList>

// Port of src/windows_title_bar.py: a window with the normal Windows frame whose caption, border and caption text
// colours follow the app theme through DWM. Measures whether the caption keeps up with a theme fade.
class TitleBarFade {
public:
	explicit TitleBarFade(const QDir &outputFolder);
	int run();

private:
	void line(const QString &text);

	QDir m_outputFolder;
	QStringList m_lines;
};
