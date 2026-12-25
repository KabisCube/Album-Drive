// button_sounds.ButtonSounds and case_sounds.CaseSounds: the interface's short sounds, each a QSoundEffect for low
// latency, played on the chosen audio output (audio_devices.selected_output). QML works out each sound's gain from
// the settings and the music volume, and the button sound's depth from the thickness.
#pragma once

#include <QObject>
#include <QString>
#include <array>

class QMediaDevices;
class QSoundEffect;

class InterfaceSounds : public QObject
{
	Q_OBJECT
	// False keeps every sound silent (the development checks run on the user's own speakers); played() still says
	// what would have played.
	Q_PROPERTY(bool audible READ audible WRITE setAudible NOTIFY audibleChanged)
	// The chosen output's id as hex (the audio_output_device setting), "" for the system's default.
	Q_PROPERTY(QString outputDevice READ outputDevice WRITE setOutputDevice NOTIFY outputDeviceChanged)

public:
	explicit InterfaceSounds(QObject *parent = nullptr);
	~InterfaceSounds() override;

	bool audible() const { return m_audible; }
	void setAudible(bool audible);
	QString outputDevice() const { return m_outputDevice; }
	void setOutputDevice(const QString &outputDevice);

	// ButtonSounds.prepare: the voices load the click for this depth (1 to 12; 0 unloads it) at this gain.
	Q_INVOKABLE void prepareButton(int depth, qreal gain);
	// ButtonSounds.play: the next of the voices plays the click, if it has loaded (several can sound at once).
	Q_INVOKABLE void playButton(int depth, qreal gain);
	// CaseSounds.play: "open" or "close", from its start, if its gain is above 0 and it has loaded.
	Q_INVOKABLE void playCase(const QString &action, qreal gain);
	// haptics.press_haptic: on Android the keyboard tap, which follows the phone's touch feedback setting; elsewhere
	// nothing.
	Q_INVOKABLE void pressHaptic();

signals:
	void audibleChanged();
	void outputDeviceChanged();
	// What played (or, not audible, would have): "button-<depth>" or "case-<action>", at the gain, and whether its
	// voice had loaded the sound (QSoundEffect::Ready; one that has not stays silent, as in Python).
	void played(const QString &sound, qreal gain, bool ready);

private:
	void updateOutput();
	void shutdown();

	static constexpr int kButtonVoices = 4;
	static constexpr int kButtonDepths = 12;
	bool m_audible = true;
	bool m_shuttingDown = false;
	QString m_outputDevice;
	int m_buttonDepth = -1;
	int m_nextVoice = 0;
	std::array<QSoundEffect *, kButtonVoices> m_buttonVoices{};
	QSoundEffect *m_openVoice = nullptr;
	QSoundEffect *m_closeVoice = nullptr;
	QMediaDevices *m_devices = nullptr;
};
