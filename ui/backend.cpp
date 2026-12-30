#include "backend.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusVariant>
#include <QDesktopServices>
#include <QEventLoop>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <QVariantList>
#include <QJsonDocument>
#include <QJsonObject>
#include <QThread>
#include <QTimer>

static bool isFlatpak()
{
    return QFileInfo::exists(QStringLiteral("/.flatpak-info"))
        || !qEnvironmentVariable("FLATPAK_ID").isEmpty();
}

static QString findRoot()
{
    const QString env = qEnvironmentVariable("ASUSTUF_ROOT");
    if (!env.isEmpty() && QFileInfo::exists(env + "/gamevisual/index.json"))
        return QDir(env).canonicalPath();
    if (isFlatpak() && QFileInfo::exists(QStringLiteral("/app/share/asustuf-armoury/gamevisual/index.json")))
        return QStringLiteral("/app/share/asustuf-armoury");
    QDir dir(QCoreApplication::applicationDirPath());
    for (int i = 0; i < 5; ++i) {
        if (QFileInfo::exists(dir.absoluteFilePath("gamevisual/index.json")))
            return dir.canonicalPath();
        if (!dir.cdUp())
            break;
    }
    QString cwd = QDir::currentPath();
    if (QFileInfo::exists(cwd + "/gamevisual/index.json"))
        return QDir(cwd).canonicalPath();
    return QStringLiteral("/usr/local/lib/asustuf-armoury");
}

Backend::Backend(QObject *parent)
    : QObject(parent)
    , m_root(findRoot())
{
}

bool Backend::iconsOriginalAvailable() const
{
    return QFileInfo::exists(m_root + QStringLiteral("/ui/qml/icons-original"));
}

bool Backend::isFlatpak() const
{
    return ::isFlatpak();
}

QString Backend::errorJson(const QString &message) const
{
    QJsonObject o;
    o.insert(QStringLiteral("ok"), false);
    o.insert(QStringLiteral("error"), message);
    return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
}

static void tryStartHostDaemon(const QString &root)
{
    if (isFlatpak()) {
        const QString spawn = QStandardPaths::findExecutable(QStringLiteral("flatpak-spawn"));
        if (spawn.isEmpty())
            return;
        QProcess p;
        p.start(spawn, {QStringLiteral("--host"), QStringLiteral("systemctl"),
                        QStringLiteral("--user"), QStringLiteral("daemon-reload")});
        p.waitForFinished(4000);
        QProcess p2;
        p2.start(spawn, {QStringLiteral("--host"), QStringLiteral("systemctl"),
                         QStringLiteral("--user"), QStringLiteral("start"), QStringLiteral("asustufd.service")});
        p2.waitForFinished(4000);
        return;
    }
    const QString daemon = root + QStringLiteral("/daemon/target/release/asustufd");
    if (QFileInfo::exists(daemon))
        QProcess::startDetached(daemon, {QStringLiteral("--root"), root});
}

static QString runSpawnCapture(const QString &spawn, const QStringList &args, int timeoutMs, int *exitCode = nullptr)
{
    QProcess p;
    p.start(spawn, args);
    if (!p.waitForStarted(3000)) {
        if (exitCode) *exitCode = -1;
        return QString();
    }
    bool timedOut = false;
    QEventLoop loop;
    QTimer timer;
    timer.setSingleShot(true);
    timer.setInterval(timeoutMs);
    QObject::connect(&p, &QProcess::finished, &loop, &QEventLoop::quit);
    QObject::connect(&timer, &QTimer::timeout, [&]() {
        timedOut = true;
        p.kill();
        loop.quit();
    });
    timer.start();
    if (p.state() != QProcess::NotRunning)
        loop.exec();
    if (timedOut) {
        p.waitForFinished(1000);
        if (exitCode) *exitCode = -2;
        return QStringLiteral("tempo esgotado");
    }
    const QString out = QString::fromUtf8(p.readAllStandardOutput()).trimmed();
    const QString err = QString::fromUtf8(p.readAllStandardError()).trimmed();
    if (exitCode) *exitCode = p.exitCode();
    return out.isEmpty() ? err : out;
}

static QString flatpakPayloadDir(const QString &spawn, QString *error)
{
    int rc = 0;
    const QString loc = runSpawnCapture(spawn, {QStringLiteral("--host"), QStringLiteral("flatpak"),
                                                QStringLiteral("info"), QStringLiteral("--show-location"),
                                                QStringLiteral("io.github.Turie_hermano.TufControl")}, 8000, &rc);
    if (rc != 0 || loc.isEmpty() || loc.contains('\n')) {
        *error = QStringLiteral("não foi possível localizar o pacote Flatpak no host: %1").arg(loc);
        return QString();
    }
    return loc + QStringLiteral("/files/share/asustuf-armoury");
}

static QStringList warningLines(const QString &text)
{
    QStringList out;
    for (const QString &line : text.split('\n')) {
        const QString t = line.trimmed();
        if (t.contains(QStringLiteral("AVISO:")))
            out << t;
    }
    return out;
}

static QString audioFailureText(const QString &json)
{
    const QJsonDocument doc = QJsonDocument::fromJson(json.toUtf8());
    if (doc.isObject()) {
        const QJsonObject o = doc.object();
        if (o.value(QStringLiteral("error")).isString())
            return o.value(QStringLiteral("error")).toString();
    }
    return json.trimmed().left(300);
}

QString Backend::installAudioEffects()
{
    if (!isFlatpak())
        return errorJson(QStringLiteral("a instalação do Easy Effects/efeitos pelo pacote só se aplica ao Flatpak"));
    const QString spawn = QStandardPaths::findExecutable(QStringLiteral("flatpak-spawn"));
    if (spawn.isEmpty())
        return errorJson(QStringLiteral("flatpak-spawn não encontrado"));
    QString err;
    const QString payload = flatpakPayloadDir(spawn, &err);
    if (payload.isEmpty())
        return errorJson(err);
    const QString script = payload + QStringLiteral("/bin/asustuf-install-audio");
    QProcess probe;
    probe.start(spawn, {QStringLiteral("--host"), QStringLiteral("test"), QStringLiteral("-x"), script});
    probe.waitForFinished(4000);
    if (probe.exitCode() != 0)
        return errorJson(QStringLiteral("instalador de áudio ausente no pacote: %1").arg(script));
    int rc = 0;
    const QString out = runSpawnCapture(spawn, {QStringLiteral("--host"), script}, 600000, &rc);
    const QJsonDocument doc = QJsonDocument::fromJson(out.toUtf8());
    if (rc == 0 && doc.isObject() && doc.object().value(QStringLiteral("ok")).toBool())
        return QString::fromUtf8(QJsonDocument(doc.object()).toJson(QJsonDocument::Compact));
    return errorJson(QStringLiteral("falha ao instalar Easy Effects/efeitos: %1").arg(audioFailureText(out)));
}

QString Backend::installHostBackend()
{
    if (!isFlatpak())
        return errorJson(QStringLiteral("a instalação do backend pelo pacote só se aplica ao Flatpak"));
    const QString spawn = QStandardPaths::findExecutable(QStringLiteral("flatpak-spawn"));
    if (spawn.isEmpty())
        return errorJson(QStringLiteral("flatpak-spawn não encontrado"));
    // Localiza a implantação do Flatpak no host para executar o instalador
    // incluído no próprio pacote (o sandbox não pode gravar em /usr/local).
    QString locErr;
    const QString payload = flatpakPayloadDir(spawn, &locErr);
    if (payload.isEmpty())
        return errorJson(locErr);
    const QString installer = payload + QStringLiteral("/bin/asustuf-install-host");
    QProcess probe;
    probe.start(spawn, {QStringLiteral("--host"), QStringLiteral("test"), QStringLiteral("-x"), installer});
    probe.waitForFinished(4000);
    if (probe.exitCode() != 0)
        return errorJson(QStringLiteral("instalador do backend ausente no pacote: %1").arg(installer));
    QProcess proc;
    proc.setProcessChannelMode(QProcess::SeparateChannels);
    proc.start(spawn, {QStringLiteral("--host"), QStringLiteral("/usr/bin/pkexec"), installer});
    if (!proc.waitForStarted(5000))
        return errorJson(QStringLiteral("falha ao iniciar pkexec: %1").arg(proc.errorString()));
    bool timedOut = false;
    QEventLoop loop;
    QTimer timer;
    timer.setSingleShot(true);
    timer.setInterval(300000);
    QObject::connect(&proc, &QProcess::finished, &loop, &QEventLoop::quit);
    QObject::connect(&timer, &QTimer::timeout, [&]() {
        timedOut = true;
        proc.kill();
        loop.quit();
    });
    timer.start();
    if (proc.state() != QProcess::NotRunning)
        loop.exec();
    if (timedOut) {
        proc.waitForFinished(2000);
        return errorJson(QStringLiteral("tempo esgotado aguardando a autorização/instalação do backend"));
    }
    const QString out = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
    const QString err = QString::fromUtf8(proc.readAllStandardError()).trimmed();
    if (proc.exitCode() != 0) {
        return errorJson(proc.exitCode() == 126 || proc.exitCode() == 127
                             ? QStringLiteral("autenticação cancelada/negada ou pkexec indisponível")
                             : QStringLiteral("instalação do backend falhou (rc=%1): %2").arg(proc.exitCode()).arg(err.isEmpty() ? out : err));
    }
    QStringList warnings = warningLines(out + QLatin1Char('\n') + err);
    // Recarrega units de usuário e inicia o daemon recém-instalado.
    runSpawnCapture(spawn, {QStringLiteral("--host"), QStringLiteral("systemctl"),
                            QStringLiteral("--user"), QStringLiteral("daemon-reload")}, 5000);
    int rc = 0;
    const QString startOut = runSpawnCapture(spawn, {QStringLiteral("--host"), QStringLiteral("systemctl"),
                                                     QStringLiteral("--user"), QStringLiteral("enable"),
                                                     QStringLiteral("--now"), QStringLiteral("asustufd.service")}, 10000, &rc);
    if (rc != 0)
        warnings << QStringLiteral("backend instalado, mas o daemon não iniciou: %1").arg(startOut);
    // Easy Effects (Flatpak) + presets/IRS/autoload no diretório do usuário.
    const QString audioJson = installAudioEffects();
    const QJsonDocument audioDoc = QJsonDocument::fromJson(audioJson.toUtf8());
    const QJsonObject audioObj = audioDoc.object();
    if (!audioObj.value(QStringLiteral("ok")).toBool())
        warnings << QStringLiteral("backend instalado, mas Easy Effects/efeitos não foram instalados: %1")
                        .arg(audioFailureText(audioJson));
    QJsonObject o;
    o.insert(QStringLiteral("ok"), true);
    o.insert(QStringLiteral("message"), warnings.isEmpty()
                                           ? QStringLiteral("Backend, dependências e efeitos de áudio instalados.")
                                           : QStringLiteral("Backend instalado em /usr/local/lib/asustuf-armoury"));
    o.insert(QStringLiteral("installer"), installer);
    if (!audioObj.isEmpty())
        o.insert(QStringLiteral("audio"), audioObj);
    if (!warnings.isEmpty())
        o.insert(QStringLiteral("warning"), warnings.join(QStringLiteral(" ")));
    return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
}

QString Backend::callDaemon(const QString &method, const QVariantList &args, int timeoutMs)
{
    for (int attempt = 0; attempt < 2; ++attempt) {
        QDBusInterface iface(QStringLiteral("org.asustuf.Control"),
                             QStringLiteral("/org/asustuf/Control"),
                             QStringLiteral("org.asustuf.Control"),
                             QDBusConnection::sessionBus());
        iface.setTimeout(timeoutMs);
        QDBusPendingCall pending = iface.asyncCallWithArgumentList(method, args);
        QDBusMessage msg;
        bool timedOut = false;
        if (pending.isError()) {
            msg = QDBusMessage::createError(pending.error());
        } else if (pending.isFinished()) {
            msg = pending.reply();
        } else {
            QEventLoop loop;
            QTimer timer;
            timer.setSingleShot(true);
            timer.setInterval(timeoutMs);
            QDBusPendingCallWatcher watcher(pending);
            QObject::connect(&watcher, &QDBusPendingCallWatcher::finished, &loop, &QEventLoop::quit);
            QObject::connect(&timer, &QTimer::timeout, &loop, &QEventLoop::quit);
            timer.start();
            loop.exec();
            if (pending.isFinished()) {
                msg = pending.reply();
            } else {
                timedOut = true;
            }
        }
        if (timedOut) {
            return errorJson(QStringLiteral("tempo esgotado aguardando o daemon em %1 (%2 ms)").arg(method).arg(timeoutMs));
        }
        if (msg.type() != QDBusMessage::ErrorMessage) {
            if (msg.arguments().isEmpty())
                return errorJson(QStringLiteral("resposta vazia do daemon em %1").arg(method));
            const QString s = msg.arguments().constFirst().toString();
            if (s.trimmed().isEmpty())
                return errorJson(QStringLiteral("resposta vazia do daemon em %1").arg(method));
            return s;
        }
        if (attempt == 0) {
            tryStartHostDaemon(m_root);
            for (int i = 0; i < 8; ++i) {
                QThread::msleep(150);
                QDBusInterface check(QStringLiteral("org.asustuf.Control"),
                                     QStringLiteral("/org/asustuf/Control"),
                                     QStringLiteral("org.asustuf.Control"),
                                     QDBusConnection::sessionBus());
                if (check.isValid())
                    break;
            }
            continue;
        }
        return errorJson(isFlatpak()
                             ? QStringLiteral("Serviço hospedeiro indisponível. Use o botão “Instalar backend no sistema” para instalar o backend incluído neste Flatpak (o driver e os pacotes do sistema continuam no host).")
                             : QStringLiteral("daemon indisponível (%1): %2").arg(method, msg.errorMessage()));
    }
    return errorJson(QStringLiteral("daemon indisponível"));
}

QString Backend::status()
{
    return callDaemon(QStringLiteral("GetStatus"), {});
}

QString Backend::setDisplayRefresh(const QString &target)
{
    return callDaemon(QStringLiteral("SetDisplayRefresh"), {target});
}

QString Backend::applyEcoRefresh()
{
    return callDaemon(QStringLiteral("ApplyEcoRefresh"), {});
}

QString Backend::memoryProcesses()
{
    return callDaemon(QStringLiteral("GetMemoryProcesses"), {});
}

QString Backend::gpuProcesses()
{
    return callDaemon(QStringLiteral("GetGpuProcesses"), {});
}

QString Backend::releaseProcesses(const QString &pidsCsv)
{
    return callDaemon(QStringLiteral("ReleaseProcesses"), {pidsCsv});
}

QString Backend::setTouchpad(bool enabled)
{
    return callDaemon(QStringLiteral("SetTouchpad"), {enabled});
}

QString Backend::installedGames()
{
    return callDaemon(QStringLiteral("GetInstalledGames"), {}, 60000);
}

QString Backend::addedGames()
{
    return callDaemon(QStringLiteral("GetAddedGames"), {});
}

QString Backend::saveAddedGames(const QString &json)
{
    return callDaemon(QStringLiteral("SaveAddedGames"), {json});
}

QString Backend::detectAddedGames()
{
    return callDaemon(QStringLiteral("DetectAddedGames"), {}, 30000);
}

QString Backend::monitoring()
{
    return callDaemon(QStringLiteral("GetMonitoring"), {});
}

QString Backend::audio()
{
    return callDaemon(QStringLiteral("GetAudio"), {}, 45000);
}

QString Backend::checkWake()
{
    return callDaemon(QStringLiteral("CheckWake"), {});
}

QString Backend::checkUpdates()
{
    return callDaemon(QStringLiteral("CheckUpdates"), {}, 120000);
}

QString Backend::gamevisualModes()
{
    return callDaemon(QStringLiteral("ListGameVisualModes"), {});
}

QString Backend::gamevisualProfile(const QString &id)
{
    // Lê direto do disco (arquivo versionado), sem passar pelo daemon.
    static const QRegularExpression re(QStringLiteral("^[a-z0-9-]+$"));
    if (!re.match(id).hasMatch())
        return errorJson(QStringLiteral("id inválido"));
    QFile f(m_root + "/gamevisual/profiles/" + id + ".json");
    if (!f.open(QIODevice::ReadOnly))
        return errorJson(QStringLiteral("perfil não encontrado: %1").arg(id));
    return QString::fromUtf8(f.readAll());
}

QString Backend::applyGameVisual(const QString &mode, const QString &tradeoff)
{
    return callDaemon(QStringLiteral("ApplyGameVisual"), {mode, tradeoff}, 45000);
}

QString Backend::revertGameVisual()
{
    return callDaemon(QStringLiteral("RevertGameVisual"), {}, 45000);
}

QString Backend::loadAudioPreset(const QString &preset)
{
    return callDaemon(QStringLiteral("LoadAudioPreset"), {preset}, 60000);
}

QString Backend::setAudioBypass(bool bypass)
{
    return callDaemon(QStringLiteral("SetAudioBypass"), {bypass}, 60000);
}

static bool helperNeedsAuth(const QStringList &args)
{
    if (args.isEmpty())
        return false;
    const QString cmd = args.value(0);
    const QString sub = args.value(1);
    const QString sub2 = args.value(2);
    if (cmd == QStringLiteral("mux"))
        return sub == QStringLiteral("switch");
    if (cmd == QStringLiteral("gpu-mode"))
        return sub == QStringLiteral("set");
    if (cmd == QStringLiteral("eco"))
        return sub == QStringLiteral("enable") || sub == QStringLiteral("disable")
            || sub == QStringLiteral("apply-boot-profile");
    if (cmd == QStringLiteral("manual"))
        return sub == QStringLiteral("apply") || sub == QStringLiteral("reset");
    if (cmd == QStringLiteral("modern-standby"))
        return sub == QStringLiteral("enable") || sub == QStringLiteral("disable");
    if (cmd == QStringLiteral("policy")) {
        if (sub == QStringLiteral("auto"))
            return sub2 == QStringLiteral("enable") || sub2 == QStringLiteral("disable");
        return args.contains(QStringLiteral("--execute"));
    }
    if (cmd == QStringLiteral("power-sync"))
        return sub == QStringLiteral("enable") || sub == QStringLiteral("disable");
    if (cmd == QStringLiteral("cardwire"))
        return sub == QStringLiteral("start") || sub == QStringLiteral("stop") || sub == QStringLiteral("set");
    if (cmd == QStringLiteral("keyboard-rgb"))
        return args.contains(QStringLiteral("--persist"));
    return false;
}

static bool helperMaySwitchMux(const QStringList &args)
{
    const QString cmd = args.value(0);
    const QString sub = args.value(1);
    if (cmd == QStringLiteral("mux") && sub == QStringLiteral("switch"))
        return true;
    if (cmd == QStringLiteral("gpu-mode")
        && (sub == QStringLiteral("set") || sub == QStringLiteral("auto-mux")))
        return true;
    return false;
}

static QString runHelperClient(bool flatpak, const QString &spawn, const QString &helper,
                               const QStringList &args, int timeoutMs, int *rcOut)
{
    QStringList fullArgs;
    QString prog;
    if (flatpak) {
        prog = spawn;
        fullArgs << QStringLiteral("--host") << helper;
    } else {
        prog = helper;
    }
    fullArgs << args;
    return runSpawnCapture(prog, fullArgs, timeoutMs, rcOut);
}

static QString runPkexecHelper(bool flatpak, const QString &spawn, const QString &pkexec,
                               const QString &helper, const QStringList &args, int timeoutMs, int *rcOut)
{
    QStringList prog;
    if (flatpak) {
        prog << QStringLiteral("--host") << QStringLiteral("/usr/bin/pkexec") << helper;
    } else {
        prog << helper;
    }
    prog << args;
    QProcess proc;
    proc.setProcessChannelMode(QProcess::SeparateChannels);
    proc.start(flatpak ? spawn : pkexec, prog);
    if (!proc.waitForStarted(5000)) {
        if (rcOut) *rcOut = -1;
        QJsonObject o;
        o.insert(QStringLiteral("ok"), false);
        o.insert(QStringLiteral("error"), QStringLiteral("falha ao iniciar pkexec: %1").arg(proc.errorString()));
        return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
    }
    bool timedOut = false;
    QEventLoop loop;
    QTimer timer;
    timer.setSingleShot(true);
    timer.setInterval(timeoutMs);
    QObject::connect(&proc, &QProcess::finished, &loop, &QEventLoop::quit);
    QObject::connect(&timer, &QTimer::timeout, [&]() {
        timedOut = true;
        proc.kill();
        loop.quit();
    });
    timer.start();
    if (proc.state() != QProcess::NotRunning)
        loop.exec();
    if (timedOut) {
        proc.waitForFinished(2000);
        if (rcOut) *rcOut = -2;
        QJsonObject o;
        o.insert(QStringLiteral("ok"), false);
        o.insert(QStringLiteral("error"), QStringLiteral("tempo esgotado aguardando o helper (autenticação ou operação)"));
        return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
    }
    if (rcOut) *rcOut = proc.exitCode();
    const QString out = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
    const QString err = QString::fromUtf8(proc.readAllStandardError()).trimmed();
    if (out.startsWith('{'))
        return out;
    QJsonObject o;
    o.insert(QStringLiteral("ok"), false);
    o.insert(QStringLiteral("error"), proc.exitCode() == 126 || proc.exitCode() == 127
                                         ? QStringLiteral("autenticação cancelada/negada ou pkexec indisponível")
                                         : QStringLiteral("helper não retornou JSON"));
    o.insert(QStringLiteral("rc"), proc.exitCode());
    o.insert(QStringLiteral("stdout"), out);
    o.insert(QStringLiteral("stderr"), err);
    return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
}

// Retorna true se o KWin ficou sem saída ativa depois da troca de MUX.
// Em caso de ferramenta indisponível/erro desconhecido retorna false (não
// arrisca reverter sem diagnóstico confiável).
static bool displayOutputsMissing(bool flatpak, const QString &spawn, QString *detail)
{
    QString last;
    for (int attempt = 0; attempt < 4; ++attempt) {
        QThread::msleep(attempt == 0 ? 250 : 450);
        int rc = 0;
        QString out;
        if (flatpak)
            out = runSpawnCapture(spawn, {QStringLiteral("--host"), QStringLiteral("kscreen-doctor"), QStringLiteral("-o")}, 5000, &rc);
        else
            out = runSpawnCapture(QStringLiteral("kscreen-doctor"), {QStringLiteral("-o")}, 5000, &rc);
        last = out;
        const bool noOutputs = out.contains(QStringLiteral("There are no outputs"), Qt::CaseInsensitive)
            || out.contains(QStringLiteral("no outputs"), Qt::CaseInsensitive);
        const bool hasOutput = out.contains(QStringLiteral("Output:"));
        if (!noOutputs && rc == 0 && hasOutput) {
            if (detail) *detail = QStringLiteral("saída ativa presente");
            return false;
        }
        if (!noOutputs && rc != 0) {
            if (detail) *detail = out.left(200);
            return false;
        }
        if (!noOutputs && rc == 0 && !hasOutput)
            continue;
    }
    if (detail) *detail = last.left(300);
    return true;
}

QString Backend::runHelper(const QStringList &args)
{
    const bool flatpak = isFlatpak();
    const bool admin = helperNeedsAuth(args);
    const QString installedRoot = QStringLiteral("/usr/local/lib/asustuf-armoury");
    const QString installedHelper = installedRoot + QStringLiteral("/daemon/target/release/asustuf-helper");
    const QString installedAdmin = installedRoot + QStringLiteral("/daemon/target/release/asustuf-admin");
    QString hostRoot;
    const QString envRoot = qEnvironmentVariable("ASUSTUF_HOST_ROOT");
    if (!envRoot.isEmpty())
        hostRoot = envRoot;
    else if (flatpak)
        hostRoot = installedRoot;
    else if (QFileInfo::exists(installedAdmin) || QFileInfo::exists(installedHelper))
        hostRoot = installedRoot;
    else
        hostRoot = m_root;
    const QString safeHelper = hostRoot + QStringLiteral("/daemon/target/release/asustuf-helper");
    const QString adminHelper = hostRoot + QStringLiteral("/daemon/target/release/asustuf-admin");
    const QString helper = admin ? adminHelper : safeHelper;
    if (!flatpak && !QFileInfo::exists(helper))
        return errorJson(admin
            ? QStringLiteral("asustuf-admin não encontrado: %1 (rode bin/asustuf-build-all e reinstale o backend)").arg(helper)
            : QStringLiteral("helper não compilado: %1 (rode bin/asustuf-build-all)").arg(helper));

    QString spawn;
    QString pkexecPath;
    if (flatpak) {
        spawn = QStandardPaths::findExecutable(QStringLiteral("flatpak-spawn"));
        if (spawn.isEmpty())
            return errorJson(QStringLiteral("flatpak-spawn não encontrado; execute: flatpak run --command=flatpak-spawn ..."));
    } else {
        pkexecPath = QStandardPaths::findExecutable(QStringLiteral("pkexec"));
        if (pkexecPath.isEmpty())
            return errorJson(QStringLiteral("pkexec não encontrado"));
    }

    const bool maySwitch = helperMaySwitchMux(args);
    QString prevMux;
    if (maySwitch) {
        const QString st = callDaemon(QStringLiteral("GetStatus"), {}, 5000);
        const QJsonDocument d = QJsonDocument::fromJson(st.toUtf8());
        if (d.isObject())
            prevMux = d.object().value(QStringLiteral("gpu")).toObject().value(QStringLiteral("panel_mux")).toString();
    }

    QString result;
    if (admin) {
        // Primeiro tenta a sessão administrativa já autenticada (sem senha).
        int crc = 0;
        const QString clientOut = runHelperClient(flatpak, spawn, helper, args, 240000, &crc);
        const QJsonDocument cdoc = QJsonDocument::fromJson(clientOut.toUtf8());
        if (cdoc.isObject() && !cdoc.object().value(QStringLiteral("session_unavailable")).toBool(false))
            result = QString::fromUtf8(QJsonDocument(cdoc.object()).toJson(QJsonDocument::Compact));
    }
    if (result.isEmpty()) {
        int prc = 0;
        result = runPkexecHelper(flatpak, spawn, pkexecPath, helper, args, 240000, &prc);
    }

    QJsonDocument rdoc = QJsonDocument::fromJson(result.toUtf8());
    if (maySwitch && rdoc.isObject() && rdoc.object().value(QStringLiteral("ok")).toBool()) {
        QString detail;
        if (displayOutputsMissing(flatpak, spawn, &detail)) {
            const QString prev = (prevMux == QStringLiteral("dgpu") || prevMux == QStringLiteral("igpu"))
                ? prevMux : QStringLiteral("igpu");
            QString rollbackOut;
            if (args.value(0) == QStringLiteral("gpu-mode") && args.value(1) == QStringLiteral("auto-mux")) {
                int rrc = 0;
                rollbackOut = runPkexecHelper(flatpak, spawn, pkexecPath, safeHelper,
                    {QStringLiteral("gpu-mode"), QStringLiteral("auto-mux"), prev}, 240000, &rrc);
            } else {
                const QStringList rbArgs = {QStringLiteral("mux"), QStringLiteral("switch"), prev};
                int crc = 0;
                const QString clientOut = runHelperClient(flatpak, spawn, adminHelper, rbArgs, 120000, &crc);
                const QJsonDocument cdoc = QJsonDocument::fromJson(clientOut.toUtf8());
                if (cdoc.isObject() && !cdoc.object().value(QStringLiteral("session_unavailable")).toBool(false)) {
                    rollbackOut = QString::fromUtf8(QJsonDocument(cdoc.object()).toJson(QJsonDocument::Compact));
                } else {
                    int rrc = 0;
                    rollbackOut = runPkexecHelper(flatpak, spawn, pkexecPath, adminHelper, rbArgs, 240000, &rrc);
                }
            }
            QString afterDetail;
            const bool stillMissing = displayOutputsMissing(flatpak, spawn, &afterDetail);
            QJsonObject obj = rdoc.object();
            obj.insert(QStringLiteral("ok"), false);
            obj.insert(QStringLiteral("rolled_back"), true);
            obj.insert(QStringLiteral("rollback_target"), prev);
            obj.insert(QStringLiteral("display_recovered"), !stillMissing);
            obj.insert(QStringLiteral("display_check"), detail.left(200));
            obj.insert(QStringLiteral("error"), stillMissing
                ? QStringLiteral("troca de MUX revertida para %1, mas o KWin ainda não tem saída ativa").arg(prev)
                : QStringLiteral("troca de MUX revertida automaticamente para %1: o KWin ficou sem saída ativa após a troca").arg(prev));
            const QJsonDocument rbDoc = QJsonDocument::fromJson(rollbackOut.toUtf8());
            if (rbDoc.isObject())
                obj.insert(QStringLiteral("rollback"), rbDoc.object());
            result = QString::fromUtf8(QJsonDocument(obj).toJson(QJsonDocument::Compact));
        }
    }
    return result;
}

QString Backend::openLogs()
{
    const QString path = QStringLiteral("/var/log/asustuf-lab/latest");
    if (isFlatpak()) {
        const QString spawn = QStandardPaths::findExecutable(QStringLiteral("flatpak-spawn"));
        if (!spawn.isEmpty())
            QProcess::startDetached(spawn, {QStringLiteral("--host"), QStringLiteral("xdg-open"), path});
        QJsonObject o;
        o.insert(QStringLiteral("ok"), true);
        o.insert(QStringLiteral("path"), path);
        return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
    }
    if (!QFileInfo::exists(path))
        return errorJson(QStringLiteral("nenhum log de laboratório em %1").arg(path));
    QDesktopServices::openUrl(QUrl::fromLocalFile(path));
    QJsonObject o;
    o.insert(QStringLiteral("ok"), true);
    o.insert(QStringLiteral("path"), path);
    return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
}
