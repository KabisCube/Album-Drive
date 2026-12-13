#include "artwork_image.h"

#include <QBuffer>
#include <QImageReader>

namespace {

struct Signature {
	int offset;
	QByteArray bytes;
	QByteArray format;
};

// The formats library.py accepts as cover files (.jpg, .jpeg, .png) and the usual embedded picture types.
const Signature kSignatures[] = {
	{0, QByteArray("\xFF\xD8\xFF", 3), QByteArray("jpeg")},
	{0, QByteArray("\x89PNG\r\n\x1A\n", 8), QByteArray("png")},
	{0, QByteArray("GIF8"), QByteArray("gif")},
	{0, QByteArray("BM"), QByteArray("bmp")},
	{8, QByteArray("WEBP"), QByteArray("webp")},
};

QByteArray formatOf(const QByteArray &bytes)
{
	for (const Signature &signature : kSignatures) {
		if (bytes.size() >= signature.offset + signature.bytes.size()
			&& bytes.mid(signature.offset, signature.bytes.size()) == signature.bytes)
			return signature.format;
	}
	return {};
}

} // namespace

QImage decodeArtwork(const QByteArray &bytes)
{
	QByteArray data = bytes;
	QBuffer buffer(&data);
	buffer.open(QIODevice::ReadOnly);
	// With no known signature the format is empty, and Qt guesses it from the content.
	QImageReader reader(&buffer, formatOf(bytes));
	return reader.read();
}
