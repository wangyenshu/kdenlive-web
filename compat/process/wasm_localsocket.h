// Replacements for QLocalServer and QLocalSocket that connect threads of one process (AF_UNIX is unavailable)
#ifndef WASM_LOCALSOCKET_H
#define WASM_LOCALSOCKET_H
#include <QtCore/qiodevice.h>
#include <QtCore/qlist.h>
#include <QtCore/qpointer.h>
#include <memory>

struct WasmLocalPipe;
class WasmLocalSocket : public QIODevice
{
    Q_OBJECT
public:
    enum LocalSocketState { UnconnectedState = 0, ConnectingState = 2, ConnectedState = 3, ClosingState = 6 };
    Q_ENUM(LocalSocketState)
    enum LocalSocketError { ConnectionRefusedError, PeerClosedError, ServerNotFoundError, SocketAccessError, SocketResourceError, SocketTimeoutError,
        DatagramTooLargeError, ConnectionError, UnsupportedSocketOperationError = 10, UnknownSocketError = -1, OperationError = 19 };
    Q_ENUM(LocalSocketError)
    explicit WasmLocalSocket(QObject *parent = nullptr);
    ~WasmLocalSocket() override;
    void connectToServer(const QString &name, OpenMode mode = ReadWrite);
    void disconnectFromServer();
    void abort() { disconnectFromServer(); }
    LocalSocketState state() const { return m_state; }
    LocalSocketError error() const { return UnknownSocketError; }
    bool flush() { return true; }
    bool waitForConnected(int = 30000) { return m_state == ConnectedState; }
    bool waitForDisconnected(int = 30000) { return true; }
    bool isSequential() const override { return true; }
    qint64 bytesAvailable() const override;
    void close() override { disconnectFromServer(); }
Q_SIGNALS:
    void connected();
    void disconnected();
    void errorOccurred(WasmLocalSocket::LocalSocketError);
    void stateChanged(WasmLocalSocket::LocalSocketState);
protected:
    qint64 readData(char *data, qint64 maxlen) override;
    qint64 writeData(const char *data, qint64 len) override;
private:
    friend class WasmLocalServer;
    void attach(std::shared_ptr<WasmLocalPipe> pipe, int side, OpenMode mode);
    void peerClosed();
    std::shared_ptr<WasmLocalPipe> m_pipe;
    int m_side = 0;
    LocalSocketState m_state = UnconnectedState;
};

class WasmLocalServer : public QObject
{
    Q_OBJECT
public:
    enum SocketOption { NoOptions = 0, UserAccessOption = 1, GroupAccessOption = 2, OtherAccessOption = 4, WorldAccessOption = 7 };
    explicit WasmLocalServer(QObject *parent = nullptr) : QObject(parent) {}
    ~WasmLocalServer() override { close(); }
    void setSocketOptions(int) {}
    bool listen(const QString &name);
    void close();
    bool isListening() const { return !m_name.isEmpty(); }
    QString serverName() const { return m_name; }
    QString fullServerName() const { return m_name; }
    QString errorString() const { return {}; }
    bool hasPendingConnections() const { return !m_pending.isEmpty(); }
    WasmLocalSocket *nextPendingConnection() { return m_pending.isEmpty() ? nullptr : m_pending.takeFirst(); }
    static bool removeServer(const QString &) { return true; }
Q_SIGNALS:
    void newConnection();
private:
    friend class WasmLocalSocket;
    QString m_name;
    QList<WasmLocalSocket *> m_pending;
};
// Include Qt's headers before redefining the class names
#if __has_include(<QtNetwork/qlocalserver.h>)
#include <QtNetwork/qlocalserver.h>
#include <QtNetwork/qlocalsocket.h>
#endif
#define QLocalSocket WasmLocalSocket
#define QLocalServer WasmLocalServer
#endif
