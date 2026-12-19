#include "interface_font.h"

#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>

namespace {
const QString kRoundFamily = QStringLiteral("Album Round");
// The application font's point size, as the Python app gives it.
constexpr int kPointSize = 10;
}  // namespace

InterfaceFont::InterfaceFont(const QStringList &roundFallbacks, QObject *parent)
	: QObject(parent)
	, m_roundFallbacks(roundFallbacks)
{
}

void InterfaceFont::apply(const QString &family)
{
	QFont font(family, kPointSize);
	QStringList families{family};
	if (family == kRoundFamily)
		for (const QString &fallback : m_roundFallbacks)
			if (!families.contains(fallback))
				families.append(fallback);
	font.setFamilies(families);
	font.setStyleStrategy(QFont::StyleStrategy(QFont::ContextFontMerging | QFont::PreferAntialias));
	font.setHintingPreference(family == kRoundFamily ? QFont::PreferNoHinting : QFont::PreferDefaultHinting);
	if (QGuiApplication::font() != font)
		QGuiApplication::setFont(font);
}
