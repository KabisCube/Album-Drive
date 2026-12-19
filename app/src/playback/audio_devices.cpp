#include "audio_devices.h"

#include <QMediaDevices>

QAudioDevice selectedAudioOutput(const QString &outputDevice)
{
	if (!outputDevice.isEmpty()) {
		for (const QAudioDevice &output : QMediaDevices::audioOutputs())
			if (QString::fromLatin1(output.id().toHex()) == outputDevice)
				return output;
	}
	return QMediaDevices::defaultAudioOutput();
}
