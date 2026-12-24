#include "wasm_localsocket.h"
#include <QtCore/QHash>
#include <cstring>
#include <mutex>

struct WasmLocalPipe { std::mutex m; QByteArray data[2]; WasmLocalSocket *end[2] = {nullptr, nullptr}; };
static std::mutex serversLock;
static QHash<QString, WasmLocalServer *> &servers() { static QHash<QString, WasmLocalServer *> s; return s; }

WasmLocalSocket::WasmLocalSocket(QObject *parent) : QIODevice(parent) {}
WasmLocalSocket::~WasmLocalSocket() { blockSignals(true); disconnectFromServer(); }
void WasmLocalSocket::attach(std::shared_ptr<WasmLocalPipe> pipe, int side, OpenMode mode)
{
    m_pipe = std::move(pipe);
    m_side = side;
    { std::lock_guard g(m_pipe->m); m_pipe->end[side] = this; }
    m_state = ConnectedState;
    QIODevice::open(mode | Unbuffered);
}
void WasmLocalSocket::connectToServer(const QString &name, OpenMode mode)
{
    if (m_state == ConnectedState) return;
    std::unique_lock g(serversLock);
    WasmLocalServer *server = servers().value(name);
    if (!server) { QMetaObject::invokeMethod(this, [this] { Q_EMIT errorOccurred(ServerNotFoundError); }, Qt::QueuedConnection); return; }
    auto pipe = std::make_shared<WasmLocalPipe>();
    attach(pipe, 0, mode);
    QMetaObject::invokeMethod(server, [server, pipe] {
        const QPointer<WasmLocalSocket> s = new WasmLocalSocket(server);
        s->attach(pipe, 1, ReadWrite);
        server->m_pending << s;
        Q_EMIT server->newConnection();
        if (s && s->bytesAvailable() > 0) Q_EMIT s->readyRead();
    }, Qt::QueuedConnection);
    g.unlock(); // connected slots may call into WasmLocalServer
    Q_EMIT connected();
}
void WasmLocalSocket::disconnectFromServer()
{
    if (m_state != ConnectedState) return;
    m_state = UnconnectedState;
    {
        std::lock_guard g(m_pipe->m);
        m_pipe->end[m_side] = nullptr;
        if (auto *peer = m_pipe->end[1 - m_side]) QMetaObject::invokeMethod(peer, [peer] { peer->peerClosed(); }, Qt::QueuedConnection);
    }
    QIODevice::close();
    Q_EMIT disconnected();
}
void WasmLocalSocket::peerClosed()
{
    if (m_state != ConnectedState) return;
    m_state = UnconnectedState;
    { std::lock_guard g(m_pipe->m); m_pipe->end[m_side] = nullptr; }
    Q_EMIT disconnected(); // received data remains readable
}
qint64 WasmLocalSocket::bytesAvailable() const
{
    if (!m_pipe) return 0;
    std::lock_guard g(m_pipe->m);
    return m_pipe->data[m_side].size() + QIODevice::bytesAvailable();
}
qint64 WasmLocalSocket::readData(char *out, qint64 maxlen)
{
    if (!m_pipe) return -1;
    std::lock_guard g(m_pipe->m);
    QByteArray &b = m_pipe->data[m_side];
    const qint64 n = qMin<qint64>(maxlen, b.size());
    memcpy(out, b.constData(), n);
    b.remove(0, n);
    return n;
}
qint64 WasmLocalSocket::writeData(const char *data, qint64 len)
{
    if (!m_pipe) return -1;
    std::lock_guard g(m_pipe->m);
    m_pipe->data[1 - m_side].append(data, len);
    if (auto *peer = m_pipe->end[1 - m_side]) QMetaObject::invokeMethod(peer, [peer] { Q_EMIT peer->readyRead(); }, Qt::QueuedConnection);
    return len;
}
bool WasmLocalServer::listen(const QString &name)
{
    std::lock_guard g(serversLock);
    if (servers().contains(name)) return false;
    servers().insert(name, this);
    m_name = name;
    return true;
}
void WasmLocalServer::close()
{
    std::lock_guard g(serversLock);
    if (!m_name.isEmpty()) servers().remove(m_name);
    m_name.clear();
}
