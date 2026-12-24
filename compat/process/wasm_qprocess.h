// QProcess for WebAssembly: "programs" are functions linked into the binary, each run on its own thread.
// Same public API as Qt's class, so callers compile unchanged. Installed next to QtCore's qprocess.h.
#ifndef WASM_QPROCESS_H
#define WASM_QPROCESS_H
#include <QtCore/qiodevice.h>
#include <QtCore/qprocess.h>
#include <QtCore/qstringlist.h>
#include <functional>
#include <memory>

struct WasmProcessPrivate;

class QProcess : public QIODevice
{
    Q_OBJECT
public:
    enum ProcessError { FailedToStart, Crashed, Timedout, ReadError, WriteError, UnknownError };
    Q_ENUM(ProcessError)
    enum ProcessState { NotRunning, Starting, Running };
    Q_ENUM(ProcessState)
    enum ProcessChannel { StandardOutput = 0, StandardError = 1 };
    Q_ENUM(ProcessChannel)
    enum ProcessChannelMode { SeparateChannels, MergedChannels, ForwardedChannels, ForwardedOutputChannel, ForwardedErrorChannel };
    Q_ENUM(ProcessChannelMode)
    enum InputChannelMode { ManagedInputChannel, ForwardedInputChannel };
    Q_ENUM(InputChannelMode)
    enum ExitStatus { NormalExit, CrashExit };
    Q_ENUM(ExitStatus)

    explicit QProcess(QObject *parent = nullptr);
    ~QProcess() override;

    void start(const QString &program, const QStringList &arguments = {}, OpenMode mode = ReadWrite);
    void start(OpenMode mode = ReadWrite);
    void startCommand(const QString &command, OpenMode mode = ReadWrite);
    bool startDetached(qint64 *pid = nullptr);
    static bool startDetached(const QString &program, const QStringList &arguments = {}, const QString &workingDirectory = {}, qint64 *pid = nullptr);
    static int execute(const QString &program, const QStringList &arguments = {});

    QString program() const;
    void setProgram(const QString &program);
    QStringList arguments() const;
    void setArguments(const QStringList &arguments);
    ProcessChannelMode processChannelMode() const;
    void setProcessChannelMode(ProcessChannelMode mode);
    InputChannelMode inputChannelMode() const { return ManagedInputChannel; }
    void setInputChannelMode(InputChannelMode) {}
    ProcessChannel readChannel() const;
    void setReadChannel(ProcessChannel channel);
    void closeReadChannel(ProcessChannel) {}
    void closeWriteChannel() {}
    void setStandardInputFile(const QString &) {}
    void setStandardOutputFile(const QString &fileName, OpenMode mode = Truncate);
    void setStandardErrorFile(const QString &fileName, OpenMode mode = Truncate);
    void setStandardOutputProcess(QProcess *) {}
    QString workingDirectory() const;
    void setWorkingDirectory(const QString &dir);
    void setProcessEnvironment(const QProcessEnvironment &environment);
    QProcessEnvironment processEnvironment() const;
    void setEnvironment(const QStringList &) {}
    QStringList environment() const { return processEnvironment().toStringList(); }
    static QStringList systemEnvironment();
    static QString nullDevice() { return QStringLiteral("/dev/null"); }
    static QStringList splitCommand(QStringView command);

    ProcessError error() const;
    ProcessState state() const;
    qint64 processId() const;
    int exitCode() const;
    ExitStatus exitStatus() const;
    bool waitForStarted(int msecs = 30000);
    bool waitForReadyRead(int msecs = 30000) override;
    bool waitForBytesWritten(int = 30000) override { return true; }
    bool waitForFinished(int msecs = 30000);
    QByteArray readAllStandardOutput();
    QByteArray readAllStandardError();
    qint64 bytesAvailable() const override;
    bool isSequential() const override { return true; }
    void close() override;

public Q_SLOTS:
    void terminate();
    void kill();

Q_SIGNALS:
    void started();
    void finished(int exitCode, QProcess::ExitStatus exitStatus = NormalExit);
    void errorOccurred(QProcess::ProcessError error);
    void stateChanged(QProcess::ProcessState state);
    void readyReadStandardOutput();
    void readyReadStandardError();

protected:
    qint64 readData(char *data, qint64 maxlen) override;
    qint64 writeData(const char *, qint64 len) override { return len; }

private:
    void drain();
    void setState(ProcessState s);
    std::shared_ptr<WasmProcessPrivate> d;
    friend struct WasmProcessPrivate;
};

// Interface available to a running program
class WasmProgramContext
{
public:
    virtual ~WasmProgramContext() = default;
    virtual void write(int fd, const char *data, size_t len) = 0; // 1: stdout, 2: stderr
    virtual bool stopRequested() const = 0;
    // The callback runs on the thread that calls kill(), with the process locked. It must not write output or block.
    virtual void onStop(std::function<void()> callback) = 0;
};
using WasmProgram = std::function<int(WasmProgramContext &, const QStringList &args)>;
void wasmRegisterProgram(const QString &name, WasmProgram program, bool exclusive = false);
bool wasmHasProgram(const QString &name);

extern "C" {
// Context of the process that owns the calling thread; used to redirect stdio of C programs
void *wasm_proc_current(void);
void wasm_proc_adopt(void *context);
}
#endif
