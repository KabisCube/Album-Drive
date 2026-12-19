// audio_devices.selected_output: the output the audio_output_device setting names (an output's id as hex), else
// the system's default, shared by the music (Playback) and the interface sounds (InterfaceSounds).
#pragma once

#include <QAudioDevice>
#include <QString>

QAudioDevice selectedAudioOutput(const QString &outputDevice);
