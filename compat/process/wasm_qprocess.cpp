#include "wasm_qprocess.h"
#include <QtCore/QCoreApplication>
#include <QtCore/QDir>
#include <QtCore/QElapsedTimer>
#include <QtCore/QEventLoop>
#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QHash>
#include <QtCore/QPointer>
#include <QtCore/QThread>
#include <QtCore/QTimer>
#include <condition_variable>
#include <cstdarg>
#include <emscripten/threading.h>
#include <mutex>
#include <pthread.h>
#include <unistd.h>

namespace {
struct Entry { WasmProgram run; bool exclusive; std::shared_ptr<std::mutex> lock; };
QHash<QString, Entry> &registry() { static QHash<QString, Entry> r; return r; }
std::mutex &registryLock() { static std::mutex m; return m; }
std::atomic<qint64> nextPid{1000};
thread_local WasmProgramContext *currentContext = nullptr;
bool findProgram(const QString &program, Entry &e)
{
    std::lock_guard g(registryLock());
    const auto it = registry().constFind(QFileInfo(program).fileName());
    if (it == registry().constEnd()) return false;
    e = *it;
    return true;
}
}

// State shared by the QProcess object and the program's thread. Either may outlive the other.
struct WasmProcessPrivate : WasmProgramContext, std::enable_shared_from_this<WasmProcessPrivate>
{
    std::mutex m;
    std::condition_variable cv;
    QProcess *q = nullptr; // guarded by m
    // owned by the QProcess' thread
    QString program, workDir, outFile, errFile;
    QStringList args;
    QProcessEnvironment env;
    QProcess::ProcessChannelMode mode = QProcess::SeparateChannels;
    QProcess::ProcessChannel readChannel = QProcess::StandardOutput;
    QProcess::ProcessState state = QProcess::NotRunning;
    QProcess::ProcessError error = QProcess::UnknownError;
    QProcess::ExitStatus status = QProcess::NormalExit;
    int exitCode = 0;
    qint64 pid = 0;
    // guarded by m
    QByteArray out[2];
    bool fresh[2] = {false, false}, done = false, drainQueued = false, detached = false;
    int result = 0;
    std::atomic<bool> stop{false};
    std::function<void()> stopCallback;
    std::unique_ptr<QFile> files[2];
    Entry entry;

    void notify() // m held
    {
        cv.notify_all();
        if (q && !drainQueued) {
            drainQueued = true;
            QMetaObject::invokeMethod(q, [q = q] { q->drain(); }, Qt::QueuedConnection);
        }
    }
    void write(int fd, const char *data, size_t len) override
    {
        std::lock_guard g(m);
        int i = fd == 2 && mode != QProcess::MergedChannels ? 1 : 0;
        if (files[i]) { files[i]->write(data, len); return; }
        if (mode == QProcess::ForwardedChannels || (i == 0 && mode == QProcess::ForwardedOutputChannel) || (i == 1 && mode == QProcess::ForwardedErrorChannel)) { fwrite(data, 1, len, stderr); return; }
        if (detached) return;
        out[i].append(data, qsizetype(len));
        fresh[i] = true;
        notify();
    }
    bool stopRequested() const override { return stop; }
    void onStop(std::function<void()> cb) override
    {
        std::lock_guard g(m);
        stopCallback = cb;
        if (stop && cb) cb();
    }
    static void *threadMain(void *p)
    {
        std::unique_ptr<std::shared_ptr<WasmProcessPrivate>> holder(static_cast<std::shared_ptr<WasmProcessPrivate> *>(p));
        auto d = *holder;
        int rc = 1;
        {
            std::unique_lock<std::mutex> one;
            if (d->entry.exclusive) {
                one = std::unique_lock(*d->entry.lock, std::defer_lock);
                while (!d->stop && !one.try_lock()) usleep(5000); // kill() also ends a process that is still waiting for the lock
            }
            currentContext = d.get();
            if (!d->stop) rc = d->entry.run(*d, QStringList{d->program} + d->args);
            currentContext = nullptr;
        }
        std::lock_guard g(d->m);
        d->stopCallback = {};
        for (auto &f : d->files) f.reset();
        d->result = rc;
        d->done = true;
        d->notify();
        return nullptr;
    }
    bool launch()
    {
        pid = ++nextPid;
        const QString names[2] = {outFile, errFile};
        for (int i = 0; i < 2; i++)
            if (!names[i].isEmpty()) {
                files[i] = std::make_unique<QFile>(names[i]);
                if (!files[i]->open(QIODevice::WriteOnly)) files[i].reset();
            }
        pthread_attr_t a;
        pthread_attr_init(&a);
        pthread_attr_setstacksize(&a, 4 << 20);
        pthread_attr_setdetachstate(&a, PTHREAD_CREATE_DETACHED);
        pthread_t t;
        auto *self = new std::shared_ptr<WasmProcessPrivate>(shared_from_this());
        const int rc = pthread_create(&t, &a, threadMain, self);
        pthread_attr_destroy(&a);
        if (rc) delete self;
        return rc == 0;
    }
};

void wasmRegisterProgram(const QString &name, WasmProgram program, bool exclusive)
{
    std::lock_guard g(registryLock());
    registry().insert(name, Entry{std::move(program), exclusive, std::make_shared<std::mutex>()});
}
bool wasmHasProgram(const QString &name) { Entry e; return findProgram(name, e); }

QProcess::QProcess(QObject *parent) : QIODevice(parent), d(std::make_shared<WasmProcessPrivate>()) { d->q = this; }
QProcess::~QProcess()
{
    if (d->state != NotRunning) kill();
    std::lock_guard g(d->m);
    d->q = nullptr;
}

void QProcess::setState(ProcessState s)
{
    if (d->state == s) return;
    d->state = s;
    Q_EMIT stateChanged(s);
}

void QProcess::start(const QString &program, const QStringList &arguments, OpenMode mode)
{
    d->program = program;
    d->args = arguments;
    start(mode);
}
void QProcess::start(OpenMode mode)
{
    if (d->state != NotRunning) { qWarning("QProcess::start: Process is already running"); return; }
    // Use new shared state: the thread of a previous run may not have finished yet
    auto n = std::make_shared<WasmProcessPrivate>();
    {
        std::lock_guard g(d->m);
        n->program = d->program; n->args = d->args; n->env = d->env; n->workDir = d->workDir; n->outFile = d->outFile; n->errFile = d->errFile;
        n->mode = d->mode; n->readChannel = d->readChannel;
        d->q = nullptr;
    }
    n->q = this;
    d = n;
    QIODevice::open(mode | Unbuffered);
    setState(Starting);
    if (!findProgram(d->program, d->entry) || !d->launch()) {
        d->error = FailedToStart;
        setErrorString(QStringLiteral("%1 is not available in the browser build").arg(d->program));
        QIODevice::close();
        setState(NotRunning);
        Q_EMIT errorOccurred(FailedToStart);
        return;
    }
    setState(Running);
    Q_EMIT started();
}
void QProcess::startCommand(const QString &command, OpenMode mode)
{
    QStringList a = splitCommand(command);
    if (a.isEmpty()) return;
    const QString p = a.takeFirst();
    start(p, a, mode);
}
bool QProcess::startDetached(qint64 *pid) { return startDetached(d->program, d->args, d->workDir, pid); }
bool QProcess::startDetached(const QString &program, const QStringList &arguments, const QString &, qint64 *pid)
{
    auto d = std::make_shared<WasmProcessPrivate>();
    d->program = program;
    d->args = arguments;
    d->detached = true;
    if (!findProgram(program, d->entry) || !d->launch()) return false;
    if (pid) *pid = d->pid;
    return true;
}
int QProcess::execute(const QString &program, const QStringList &arguments)
{
    QProcess p;
    p.setProcessChannelMode(ForwardedChannels);
    p.start(program, arguments);
    if (p.error() == FailedToStart || !p.waitForFinished(-1)) return -2;
    return p.exitStatus() == NormalExit ? p.exitCode() : -1;
}

// Emits the signals for new output and completion. Runs in the thread of the QProcess object.
void QProcess::drain()
{
    QPointer<QProcess> guard(this);
    auto keep = d;
    bool ready[2], done;
    {
        std::lock_guard g(d->m);
        d->drainQueued = false;
        for (int i = 0; i < 2; i++) { ready[i] = d->fresh[i]; d->fresh[i] = false; }
        done = d->done;
    }
    if (d->state != Running) return;
    for (int i = 0; i < 2; i++) {
        if (!ready[i]) continue;
        if (i == 0) Q_EMIT readyReadStandardOutput(); else Q_EMIT readyReadStandardError();
        if (!guard || d != keep) return;
        if (int(d->readChannel) == i) Q_EMIT readyRead();
        if (!guard || d != keep) return;
    }
    if (done) {
        d->exitCode = d->result;
        d->status = d->stop ? CrashExit : NormalExit;
        if (d->stop) d->error = Crashed;
        setState(NotRunning);
        if (!guard || d != keep) return;
        if (d->stop) Q_EMIT errorOccurred(Crashed);
        if (!guard || d != keep) return;
        Q_EMIT finished(d->exitCode, d->status);
    }
}

// The main thread has to serve worker start-up and file system calls, so it waits in an event loop
template<typename Predicate> static bool waitUntil(WasmProcessPrivate *d, int msecs, Predicate ready)
{
    QElapsedTimer t;
    t.start();
    if (emscripten_is_main_browser_thread()) {
        while (true) {
            { std::lock_guard g(d->m); if (ready()) return true; }
            if (msecs >= 0 && t.elapsed() >= msecs) return false;
            QEventLoop loop;
            QTimer::singleShot(10, &loop, &QEventLoop::quit);
            loop.exec(QEventLoop::ExcludeUserInputEvents);
        }
    }
    std::unique_lock g(d->m);
    if (msecs < 0) { d->cv.wait(g, ready); return true; }
    return d->cv.wait_for(g, std::chrono::milliseconds(msecs), ready);
}
bool QProcess::waitForStarted(int) { return d->state == Running || (d->state == NotRunning && d->error != FailedToStart && d->pid); }
bool QProcess::waitForReadyRead(int msecs)
{
    if (d->state != Running) return false;
    auto keep = d;
    const int c = d->readChannel;
    waitUntil(keep.get(), msecs, [&] { return keep->fresh[c] || keep->done || !keep->out[c].isEmpty(); });
    std::unique_lock g(keep->m);
    const bool has = !keep->out[c].isEmpty();
    g.unlock();
    drain();
    return has;
}
bool QProcess::waitForFinished(int msecs)
{
    if (d->state == NotRunning) return false;
    auto keep = d;
    QPointer<QProcess> guard(this);
    QElapsedTimer t;
    t.start();
    // Deliver output that arrives while waiting, as QProcess does. Kdenlive's jobs parse their progress from it.
    while (true) {
        const int left = msecs < 0 ? -1 : int(qMax<qint64>(0, msecs - t.elapsed()));
        if (!waitUntil(keep.get(), left, [&] { return keep->done || keep->fresh[0] || keep->fresh[1]; })) { if (guard) d->error = Timedout; return false; }
        if (guard && d == keep) drain();
        std::lock_guard g(keep->m);
        if (keep->done && !keep->fresh[0] && !keep->fresh[1]) break;
        if (!guard || d != keep) return true;
    }
    if (guard && d == keep) drain();
    return true;
}

QByteArray QProcess::readAllStandardOutput() { std::lock_guard g(d->m); return std::exchange(d->out[0], {}); }
QByteArray QProcess::readAllStandardError() { std::lock_guard g(d->m); return std::exchange(d->out[1], {}); }
qint64 QProcess::bytesAvailable() const { std::lock_guard g(d->m); return d->out[d->readChannel].size() + QIODevice::bytesAvailable(); }
qint64 QProcess::readData(char *data, qint64 maxlen)
{
    std::lock_guard g(d->m);
    QByteArray &b = d->out[d->readChannel];
    const qint64 n = qMin<qint64>(maxlen, b.size());
    memcpy(data, b.constData(), n);
    b.remove(0, n);
    return n == 0 && d->done ? -1 : n;
}
void QProcess::close()
{
    if (d->state != NotRunning) { kill(); waitForFinished(-1); }
    QIODevice::close();
}
void QProcess::terminate() { kill(); }
void QProcess::kill()
{
    // The callback writes to thread-local memory of the program's thread, which cannot exit while the lock is held
    std::lock_guard g(d->m);
    if (d->done || d->state == NotRunning) return;
    d->stop = true;
    if (d->stopCallback) d->stopCallback();
}

QString QProcess::program() const { return d->program; }
void QProcess::setProgram(const QString &p) { d->program = p; }
QStringList QProcess::arguments() const { return d->args; }
void QProcess::setArguments(const QStringList &a) { d->args = a; }
QProcess::ProcessChannelMode QProcess::processChannelMode() const { return d->mode; }
void QProcess::setProcessChannelMode(ProcessChannelMode m) { d->mode = m; }
QProcess::ProcessChannel QProcess::readChannel() const { return d->readChannel; }
void QProcess::setReadChannel(ProcessChannel c) { d->readChannel = c; }
void QProcess::setStandardOutputFile(const QString &f, OpenMode) { d->outFile = f; }
void QProcess::setStandardErrorFile(const QString &f, OpenMode) { d->errFile = f; }
QString QProcess::workingDirectory() const { return d->workDir; }
void QProcess::setWorkingDirectory(const QString &w) { d->workDir = w; }
void QProcess::setProcessEnvironment(const QProcessEnvironment &e) { d->env = e; }
QProcessEnvironment QProcess::processEnvironment() const { return d->env; }
QStringList QProcess::systemEnvironment() { return QProcessEnvironment::systemEnvironment().toStringList(); }
QProcess::ProcessError QProcess::error() const { return d->error; }
QProcess::ProcessState QProcess::state() const { return d->state; }
qint64 QProcess::processId() const { return d->state == NotRunning ? 0 : d->pid; }
int QProcess::exitCode() const { return d->exitCode; }
QProcess::ExitStatus QProcess::exitStatus() const { return d->status; }
extern "C" {
void *wasm_proc_current(void) { return currentContext; }
void wasm_proc_adopt(void *c) { currentContext = static_cast<WasmProgramContext *>(c); }
static void put(FILE *f, const char *s, size_t n)
{
    if (f != stdout && f != stderr) { fwrite(s, 1, n, f); return; }
    if (currentContext) currentContext->write(f == stderr ? 2 : 1, s, n); else fwrite(s, 1, n, f);
}
int wasm_proc_fprintf(FILE *f, const char *fmt, ...)
{
    va_list a, b;
    va_start(a, fmt);
    va_copy(b, a);
    char small[1024];
    const int n = vsnprintf(small, sizeof small, fmt, a);
    va_end(a);
    if (n < int(sizeof small)) { if (n > 0) put(f, small, size_t(n)); }
    else { std::string big(size_t(n) + 1, '\0'); vsnprintf(big.data(), big.size(), fmt, b); put(f, big.data(), size_t(n)); }
    va_end(b);
    return n;
}
int wasm_proc_fputs(const char *s, FILE *f) { put(f, s, strlen(s)); return 0; }
struct Start { void *(*fn)(void *); void *arg; WasmProgramContext *ctx; };
static void *trampoline(void *p) { Start s = *static_cast<Start *>(p); delete static_cast<Start *>(p); currentContext = s.ctx; return s.fn(s.arg); }
int wasm_proc_thread_create(pthread_t *t, const pthread_attr_t *a, void *(*fn)(void *), void *arg)
{
    auto *s = new Start{fn, arg, currentContext};
    const int rc = pthread_create(t, a, trampoline, s);
    if (rc) delete s;
    return rc;
}
}
