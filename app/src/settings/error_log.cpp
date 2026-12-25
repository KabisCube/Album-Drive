#include "error_log.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QMutex>
#include <QStandardPaths>

#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <exception>

#if defined(Q_OS_UNIX)
#include <dlfcn.h>
#include <fcntl.h>
#include <signal.h>
#include <unistd.h>
#include <unwind.h>
#elif defined(Q_OS_WIN)
#include <csignal>
#include <fcntl.h>
#include <io.h>
#include <sys/stat.h>
#include <windows.h>
#endif

namespace {
// RotatingFileHandler(maxBytes=1024 * 1024, backupCount=2).
constexpr qint64 kRotateBytes = 1024 * 1024;
constexpr int kBackupCount = 2;
const QString kErrorsFileName = QStringLiteral("errors.log");
const QString kCrashFileName = QStringLiteral("crash.log");
const QString kFallbackFolderName = QStringLiteral("logs");
// handle_qt_message: this FFmpeg note is logged as info and not passed on (it comes for many MP3s and means nothing).
const QString kEstimateNote = QStringLiteral("FFmpeg log: Estimating duration from bitrate, this may be inaccurate");
// The characters handle_qt_message strips from the message's ends before comparing it with the note.
const QString kStrippedEnds = QStringLiteral("\"\n ");
// logging.Formatter's default asctime: local time, milliseconds after a comma.
const QString kTimeFormat = QStringLiteral("yyyy-MM-dd HH:mm:ss,zzz");
const QString kDefaultCategory = QStringLiteral("default");

// Python's logging levels, in their order; the logger takes INFO and up (setLevel(logging.INFO)).
enum class Level { Debug, Info, Warning, Error, Critical };
constexpr Level kLeastLogged = Level::Info;

const char *levelName(Level level)
{
	switch (level) {
	case Level::Debug: return "DEBUG";
	case Level::Info: return "INFO";
	case Level::Warning: return "WARNING";
	case Level::Error: return "ERROR";
	case Level::Critical: return "CRITICAL";
	}
	return "WARNING";
}

// handle_qt_message's map from Qt's message types.
Level levelOf(QtMsgType type)
{
	switch (type) {
	case QtDebugMsg: return Level::Debug;
	case QtInfoMsg: return Level::Info;
	case QtWarningMsg: return Level::Warning;
	case QtCriticalMsg: return Level::Error;
	case QtFatalMsg: return Level::Critical;
	}
	return Level::Warning;
}

struct LogState {
	QMutex mutex;
	QFile errors;
	QString folder;
	QtMessageHandler previousHandler = nullptr;
	std::terminate_handler previousTerminate = nullptr;
};

LogState &logState()
{
	static LogState state;
	return state;
}

// A message written while one is being written (a file error reported as a Qt message) only goes on to Qt's handler.
thread_local bool writingLine = false;

QString numberedPath(const QString &path, int number)
{
	return path + QLatin1Char('.') + QString::number(number);
}

// RotatingFileHandler.doRollover: errors.log.1 becomes errors.log.2 (the oldest goes), errors.log becomes .1.
void rollOver(LogState &state)
{
	const QString path = state.errors.fileName();
	state.errors.close();
	for (int number = kBackupCount - 1; number > 0; --number) {
		if (QFile::exists(numberedPath(path, number))) {
			QFile::remove(numberedPath(path, number + 1));
			QFile::rename(numberedPath(path, number), numberedPath(path, number + 1));
		}
	}
	QFile::remove(numberedPath(path, 1));
	QFile::rename(path, numberedPath(path, 1));
	// A file that cannot be opened again stays closed: nothing more is written to it.
	if (!state.errors.open(QIODevice::WriteOnly | QIODevice::Append))
		return;
}

void writeLine(Level level, const QString &text)
{
	if (level < kLeastLogged || writingLine)
		return;
	writingLine = true;
	LogState &state = logState();
	{
		QMutexLocker lock(&state.mutex);
		if (state.errors.isOpen()) {
			const QByteArray line = (QDateTime::currentDateTime().toString(kTimeFormat) + QLatin1Char(' ')
				+ QLatin1String(levelName(level)) + QLatin1Char(' ') + text + QLatin1Char('\n')).toUtf8();
			// shouldRollover: when the line would take the file to the limit (an empty file is never rolled).
			if (state.errors.size() > 0 && state.errors.size() + line.size() >= kRotateBytes)
				rollOver(state);
			if (state.errors.isOpen()) {
				state.errors.write(line);
				state.errors.flush();
			}
		}
	}
	writingLine = false;
}

void handleMessage(QtMsgType type, const QMessageLogContext &context, const QString &message)
{
	QString stripped = message;
	while (!stripped.isEmpty() && kStrippedEnds.contains(stripped.front()))
		stripped.remove(0, 1);
	while (!stripped.isEmpty() && kStrippedEnds.contains(stripped.back()))
		stripped.chop(1);
	const bool estimate = stripped == kEstimateNote;
	const QString category = context.category != nullptr ? QString::fromUtf8(context.category) : kDefaultCategory;
	writeLine(estimate ? Level::Info : levelOf(type), QStringLiteral("Qt [%1] %2").arg(category, message));
	if (estimate)
		return;
	if (logState().previousHandler != nullptr)
		logState().previousHandler(type, context, message);
}

// handle_exception: an exception nothing caught is logged before the program ends.
void handleTerminate()
{
	QString what = QStringLiteral("not a std::exception");
	if (const std::exception_ptr current = std::current_exception()) {
		try {
			std::rethrow_exception(current);
		} catch (const std::exception &error) {
			what = QString::fromUtf8(error.what());
		} catch (...) {
		}
	} else {
		what = QStringLiteral("no exception (std::terminate called)");
	}
	writeLine(Level::Error, QStringLiteral("Unhandled C++ exception: %1").arg(what));
	if (logState().previousTerminate != nullptr)
		logState().previousTerminate();
	std::abort();
}

// ---- crash.log, written from a signal handler: only async-signal-safe calls, no allocation ----
int crashFile = -1;

void writeCrash(const char *text)
{
	size_t length = std::strlen(text);
	while (length > 0) {
#if defined(Q_OS_WIN)
		const int written = _write(crashFile, text, unsigned(length));
#else
		const ssize_t written = write(crashFile, text, length);
#endif
		if (written <= 0)
			return;
		text += written;
		length -= size_t(written);
	}
}

// The digits of a number, in base 16 ("0x" first) or 10, into buffer (big enough for 64 bits and the prefix).
constexpr int kNumberDigits = 24;
constexpr unsigned kHexBase = 16;
constexpr unsigned kDecimalBase = 10;
void writeCrashNumber(std::uintmax_t number, unsigned base)
{
	char digits[kNumberDigits];
	int at = kNumberDigits - 1;
	digits[at] = '\0';
	do {
		const unsigned digit = unsigned(number % base);
		digits[--at] = char(digit < kDecimalBase ? '0' + digit : 'a' + (digit - kDecimalBase));
		number /= base;
	} while (number != 0 && at > 2);
	if (base == kHexBase) {
		digits[--at] = 'x';
		digits[--at] = '0';
	}
	writeCrash(digits + at);
}

#if defined(Q_OS_UNIX)
// faulthandler's signals and the names it gives them.
struct FatalSignal {
	int number;
	const char *name;
	struct sigaction previous;
};
FatalSignal fatalSignals[] = {
	{SIGSEGV, "Segmentation fault", {}},
	{SIGFPE, "Floating point exception", {}},
	{SIGABRT, "Aborted", {}},
	{SIGBUS, "Bus error", {}},
	{SIGILL, "Illegal instruction", {}},
};
// The handler runs on a stack of its own, so a stack overflow is written too (faulthandler's alternate stack).
constexpr size_t kCrashStackBytes = 64 * 1024;
// At most this many frames of the crashing thread are written.
constexpr int kMostFrames = 64;

struct FrameWalk {
	std::uintptr_t frames[kMostFrames];
	int count = 0;
};

_Unwind_Reason_Code addFrame(_Unwind_Context *context, void *walkPointer)
{
	auto *walk = static_cast<FrameWalk *>(walkPointer);
	const std::uintptr_t address = _Unwind_GetIP(context);
	if (address != 0)
		walk->frames[walk->count++] = address;
	return walk->count >= kMostFrames ? _URC_END_OF_STACK : _URC_NO_REASON;
}

void writeStack()
{
	FrameWalk walk;
	_Unwind_Backtrace(addFrame, &walk);
	writeCrash("Stack of the crashing thread (most recent call first):\n");
	for (int index = 0; index < walk.count; ++index) {
		const std::uintptr_t address = walk.frames[index];
		writeCrash("  #");
		writeCrashNumber(std::uintmax_t(index), kDecimalBase);
		writeCrash(" ");
		writeCrashNumber(address, kHexBase);
		// The library and the address's offset in it (for addr2line), and the nearest exported name.
		Dl_info info;
		if (dladdr(reinterpret_cast<void *>(address), &info) != 0) {
			if (info.dli_fname != nullptr) {
				writeCrash(" ");
				writeCrash(info.dli_fname);
				writeCrash(" + ");
				writeCrashNumber(address - reinterpret_cast<std::uintptr_t>(info.dli_fbase), kHexBase);
			}
			if (info.dli_sname != nullptr) {
				writeCrash(" (");
				writeCrash(info.dli_sname);
				writeCrash(" + ");
				writeCrashNumber(address - reinterpret_cast<std::uintptr_t>(info.dli_saddr), kHexBase);
				writeCrash(")");
			}
		}
		writeCrash("\n");
	}
	writeCrash("\n");
}

void handleFatalSignal(int number, siginfo_t *info, void *)
{
	FatalSignal *fatal = nullptr;
	for (FatalSignal &candidate : fatalSignals)
		if (candidate.number == number)
			fatal = &candidate;
	if (fatal == nullptr)
		return;
	// The handler that was there before takes the signal again once this one is done.
	sigaction(number, &fatal->previous, nullptr);
	if (crashFile >= 0) {
		struct timespec now {};
		clock_gettime(CLOCK_REALTIME, &now);
		writeCrash("Fatal error: ");
		writeCrash(fatal->name);
		writeCrash(" (signal ");
		writeCrashNumber(std::uintmax_t(number), kDecimalBase);
		writeCrash("), unix time ");
		writeCrashNumber(std::uintmax_t(now.tv_sec), kDecimalBase);
		writeCrash("\n");
		writeStack();
	}
	// A fault the processor raised happens again when the instruction runs again, now going to the previous
	// handler with its own details (the system's crash report keeps the faulting address); a signal sent (abort)
	// is sent again.
	const bool fromProcessor = info != nullptr && info->si_code > 0 && number != SIGABRT;
	if (!fromProcessor)
		raise(number);
}

void installCrashHandler()
{
	static void *crashStack = std::malloc(kCrashStackBytes);
	if (crashStack != nullptr) {
		stack_t alternate {};
		alternate.ss_sp = crashStack;
		alternate.ss_size = kCrashStackBytes;
		sigaltstack(&alternate, nullptr);
	}
	// The unwinder loads what it needs on its first use: done now, not in the signal handler.
	FrameWalk warmUp;
	_Unwind_Backtrace(addFrame, &warmUp);
	for (FatalSignal &fatal : fatalSignals) {
		struct sigaction action {};
		action.sa_sigaction = handleFatalSignal;
		sigemptyset(&action.sa_mask);
		action.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_NODEFER;
		sigaction(fatal.number, &action, &fatal.previous);
	}
}
#elif defined(Q_OS_WIN)
// Windows (not yet run): a structured exception nothing handled, written with its code and address (the library
// and the offset in it); abort() through SIGABRT. The exception then goes on to the system (EXCEPTION_CONTINUE_SEARCH).
LPTOP_LEVEL_EXCEPTION_FILTER previousFilter = nullptr;
constexpr int kModulePathLength = 1024;

LONG WINAPI handleUnhandledException(EXCEPTION_POINTERS *exception)
{
	if (crashFile >= 0 && exception != nullptr && exception->ExceptionRecord != nullptr) {
		const auto address = reinterpret_cast<std::uintptr_t>(exception->ExceptionRecord->ExceptionAddress);
		writeCrash("Fatal error: exception ");
		writeCrashNumber(std::uintmax_t(exception->ExceptionRecord->ExceptionCode), kHexBase);
		writeCrash(" at ");
		writeCrashNumber(address, kHexBase);
		HMODULE module = nullptr;
		char modulePath[kModulePathLength];
		if (GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
				reinterpret_cast<LPCSTR>(address), &module) && GetModuleFileNameA(module, modulePath, kModulePathLength) > 0) {
			writeCrash(" ");
			writeCrash(modulePath);
			writeCrash(" + ");
			writeCrashNumber(address - reinterpret_cast<std::uintptr_t>(module), kHexBase);
		}
		writeCrash("\n\n");
	}
	return previousFilter != nullptr ? previousFilter(exception) : EXCEPTION_CONTINUE_SEARCH;
}

void handleAbort(int number)
{
	if (crashFile >= 0)
		writeCrash("Fatal error: Aborted\n\n");
	std::signal(number, SIG_DFL);
	std::raise(number);
}

void installCrashHandler()
{
	previousFilter = SetUnhandledExceptionFilter(handleUnhandledException);
	std::signal(SIGABRT, handleAbort);
}
#else
void installCrashHandler() {}
#endif

int openCrashFile(const QString &path)
{
#if defined(Q_OS_WIN)
	return _wopen(reinterpret_cast<const wchar_t *>(path.utf16()), _O_WRONLY | _O_CREAT | _O_APPEND | _O_BINARY,
		_S_IREAD | _S_IWRITE);
#elif defined(Q_OS_UNIX)
	// rw-r--r--, as Python's open() makes it.
	constexpr mode_t kCrashFileMode = 0644;
	return open(QFile::encodeName(path).constData(), O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, kCrashFileMode);
#else
	Q_UNUSED(path)
	return -1;
#endif
}

void closeCrashFile(int file)
{
#if defined(Q_OS_WIN)
	_close(file);
#elif defined(Q_OS_UNIX)
	close(file);
#else
	Q_UNUSED(file)
#endif
}

// RuntimeErrorLog.__init__: the folder made, crash.log and errors.log opened; false when that cannot be done.
bool openFiles(const QString &folder)
{
	if (folder.isEmpty() || !QDir().mkpath(folder))
		return false;
	const QDir directory(folder);
	const int crash = openCrashFile(directory.filePath(kCrashFileName));
	if (crash < 0)
		return false;
	LogState &state = logState();
	state.errors.setFileName(directory.filePath(kErrorsFileName));
	if (!state.errors.open(QIODevice::WriteOnly | QIODevice::Append)) {
		closeCrashFile(crash);
		return false;
	}
	crashFile = crash;
	state.folder = directory.absolutePath();
	return true;
}
}

namespace ErrorLog {
QString install(const QString &folder)
{
	LogState &state = logState();
	if (!state.folder.isEmpty())
		return state.folder;
	if (!openFiles(folder)) {
		const QString fallback = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
		if (fallback.isEmpty() || !openFiles(QDir(fallback).filePath(kFallbackFolderName))) {
			qWarning("Error logging unavailable: neither %s nor the app's data folder can be written",
				qPrintable(folder));
			return {};
		}
	}
	state.previousHandler = qInstallMessageHandler(handleMessage);
	state.previousTerminate = std::set_terminate(handleTerminate);
	installCrashHandler();
	writeLine(Level::Info, QStringLiteral("Started Album Drive %1, Qt %2, executable %3").arg(
		QCoreApplication::applicationVersion(), QString::fromLatin1(qVersion()), QCoreApplication::applicationFilePath()));
	return state.folder;
}

QString folder()
{
	return logState().folder;
}
}
