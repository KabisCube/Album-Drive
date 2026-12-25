#include "interface_sounds.h"

#include "audio_devices.h"

#include <QAudioDevice>
#include <QCoreApplication>
#include <QMediaDevices>
#include <QSoundEffect>
#include <QUrl>

#ifdef Q_OS_ANDROID
#include <QJniObject>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace {
// The sounds bundled with the app (assets/sounds).
QUrl soundUrl(const QString &name)
{
	return QUrl(QStringLiteral("qrc:/sounds/%1.wav").arg(name));
}
}

InterfaceSounds::InterfaceSounds(QObject *parent)
	: QObject(parent)
{
	for (QSoundEffect *&voice : m_buttonVoices)
		voice = new QSoundEffect(this);
	m_openVoice = new QSoundEffect(this);
	m_openVoice->setSource(soundUrl(QStringLiteral("case-open")));
	m_closeVoice = new QSoundEffect(this);
	m_closeVoice->setSource(soundUrl(QStringLiteral("case-close")));
	m_devices = new QMediaDevices(this);
	connect(m_devices, &QMediaDevices::audioOutputsChanged, this, &InterfaceSounds::updateOutput, Qt::QueuedConnection);
	updateOutput();
	if (QCoreApplication *app = QCoreApplication::instance())
		connect(app, &QCoreApplication::aboutToQuit, this, &InterfaceSounds::shutdown);
}

InterfaceSounds::~InterfaceSounds()
{
	shutdown();
}

void InterfaceSounds::setAudible(bool audible)
{
	if (audible == m_audible)
		return;
	m_audible = audible;
	emit audibleChanged();
}

void InterfaceSounds::setOutputDevice(const QString &outputDevice)
{
	if (outputDevice == m_outputDevice)
		return;
	m_outputDevice = outputDevice;
	emit outputDeviceChanged();
	updateOutput();
}

// audio_devices.selected_output: the output whose id matches, else the system's default.
void InterfaceSounds::updateOutput()
{
	if (m_shuttingDown)
		return;
	const QAudioDevice device = selectedAudioOutput(m_outputDevice);
	for (QSoundEffect *voice : m_buttonVoices)
		if (voice->audioDevice() != device)
			voice->setAudioDevice(device);
	for (QSoundEffect *voice : {m_openVoice, m_closeVoice})
		if (voice->audioDevice() != device)
			voice->setAudioDevice(device);
}

void InterfaceSounds::prepareButton(int depth, qreal gain)
{
	if (m_shuttingDown)
		return;
	for (QSoundEffect *voice : m_buttonVoices)
		voice->setVolume(float(gain));
	if (depth == m_buttonDepth)
		return;
	m_buttonDepth = depth;
	for (QSoundEffect *voice : m_buttonVoices) {
		voice->stop();
		voice->setSource(depth > 0 && depth <= kButtonDepths
			? soundUrl(QStringLiteral("button-%1").arg(depth, 2, 10, QLatin1Char('0'))) : QUrl());
	}
}

void InterfaceSounds::playButton(int depth, qreal gain)
{
	if (m_shuttingDown || depth <= 0 || gain <= 0)
		return;
	prepareButton(depth, gain);
	QSoundEffect *voice = m_buttonVoices[m_nextVoice];
	m_nextVoice = (m_nextVoice + 1) % kButtonVoices;
	const bool ready = voice->status() == QSoundEffect::Ready;
	emit played(QStringLiteral("button-%1").arg(depth), gain, ready);
	if (m_audible && ready)
		voice->play();
}

void InterfaceSounds::playCase(const QString &action, qreal gain)
{
	if (m_shuttingDown)
		return;
	QSoundEffect *voice = action == QLatin1String("open") ? m_openVoice
		: action == QLatin1String("close") ? m_closeVoice : nullptr;
	if (voice == nullptr)
		return;
	updateOutput();
	voice->setVolume(float(gain));
	if (gain <= 0)
		return;
	const bool ready = voice->status() == QSoundEffect::Ready;
	emit played(QStringLiteral("case-") + action, gain, ready);
	if (m_audible && ready) {
		voice->stop();
		voice->play();
	}
}

void InterfaceSounds::shutdown()
{
	if (m_shuttingDown)
		return;
	m_shuttingDown = true;
	for (QSoundEffect *voice : m_buttonVoices) {
		voice->stop();
		voice->setSource(QUrl());
	}
	for (QSoundEffect *voice : {m_openVoice, m_closeVoice}) {
		voice->stop();
		voice->setSource(QUrl());
	}
}

void InterfaceSounds::pressHaptic()
{
#ifdef Q_OS_ANDROID
	// HapticFeedbackConstants.KEYBOARD_TAP, done on Android's main thread as views must be.
	static constexpr jint kKeyboardTap = 3;
	QNativeInterface::QAndroidApplication::runOnAndroidMainThread([] {
		const QJniObject activity = QNativeInterface::QAndroidApplication::context();
		const QJniObject window = activity.callObjectMethod("getWindow", "()Landroid/view/Window;");
		const QJniObject view = window.isValid() ? window.callObjectMethod("getDecorView", "()Landroid/view/View;")
			: QJniObject();
		if (view.isValid())
			view.callMethod<jboolean>("performHapticFeedback", "(I)Z", kKeyboardTap);
	});
#endif
}
