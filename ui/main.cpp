#include "backend.h"
#include "theme.h"

#include <QDir>
#include <QCoreApplication>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QLocalServer>
#include <QLocalSocket>
#include <QMetaObject>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlError>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>
#include <QWindow>

#include <cstdio>
#include <cstring>
#include <unistd.h>

int main(int argc, char *argv[])
{
    bool installHost = false;
    bool installAudio = false;
    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--install-host") == 0)
            installHost = true;
        else if (std::strcmp(argv[i], "--install-audio") == 0)
            installAudio = true;
    }
    if (installHost || installAudio) {
        QCoreApplication core(argc, argv);
        Backend backend;
        const QString result = installHost ? backend.installHostBackend() : backend.installAudioEffects();
        fprintf(stdout, "%s\n", qPrintable(result));
        return result.contains(QStringLiteral("\"ok\":true")) ? 0 : 1;
    }
    QGuiApplication app(argc, argv);
    QCoreApplication::setOrganizationName(QStringLiteral("asustuf"));
    QCoreApplication::setApplicationName(QStringLiteral("asustuf-control"));
    QGuiApplication::setApplicationDisplayName(QStringLiteral("TUF Control"));
    QGuiApplication::setDesktopFileName(QStringLiteral("io.github.Turie_hermano.TufControl"));
    QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));

    const QStringList args = QCoreApplication::arguments();
    const bool smoke = args.contains(QStringLiteral("--smoke-test"));
    const int shotIdx = args.indexOf(QStringLiteral("--screenshot"));
    const QString shotPath = (shotIdx >= 0 && shotIdx + 1 < args.size()) ? args.at(shotIdx + 1) : QString();
    const int pageIdx = args.indexOf(QStringLiteral("--page"));
    const int page = (pageIdx >= 0 && pageIdx + 1 < args.size()) ? args.at(pageIdx + 1).toInt() : 0;
    const int tabIdx = args.indexOf(QStringLiteral("--tab"));
    const int tab = (tabIdx >= 0 && tabIdx + 1 < args.size()) ? args.at(tabIdx + 1).toInt() : 0;
    const bool openManual = args.contains(QStringLiteral("--manual-dialog"));
    const int mtabIdx = args.indexOf(QStringLiteral("--manual-tab"));
    const int mtab = (mtabIdx >= 0 && mtabIdx + 1 < args.size()) ? args.at(mtabIdx + 1).toInt() : -1;
    int sizeW = 0, sizeH = 0;
    const int sizeIdx = args.indexOf(QStringLiteral("--size"));
    if (sizeIdx >= 0 && sizeIdx + 1 < args.size()) {
        const QStringList wh = args.at(sizeIdx + 1).toLower().split(QChar('x'));
        if (wh.size() == 2) {
            sizeW = wh.at(0).toInt();
            sizeH = wh.at(1).toInt();
        }
    }

    // Instância única: um segundo acionamento (atalho, menu, launcher) apenas
    // traz a janela já aberta para frente em vez de criar outro processo.
    // Modos de teste/instalação continuam independentes para não quebrar CI.
    const bool utilityMode = smoke || !shotPath.isEmpty();
    QLocalServer *singleServer = nullptr;
    QPointer<QQuickWindow> mainWindow;
    if (!utilityMode) {
        const QString runtimeDir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
        const QString serverPath = (runtimeDir.isEmpty() ? QDir::tempPath() : runtimeDir)
            + QStringLiteral("/asustuf-control-%1.sock").arg(static_cast<qulonglong>(::getuid()));
        QLocalSocket probe;
        probe.connectToServer(serverPath);
        if (probe.waitForConnected(250)) {
            const QByteArray token = qgetenv("XDG_ACTIVATION_TOKEN");
            probe.write("activate\n" + token + "\n");
            probe.flush();
            probe.waitForBytesWritten(250);
            probe.disconnectFromServer();
            return 0;
        }
        QLocalServer::removeServer(serverPath);
        singleServer = new QLocalServer(&app);
        singleServer->setSocketOptions(QLocalServer::UserAccessOption);
        if (!singleServer->listen(serverPath)) {
            fprintf(stderr, "aviso: single-instance indisponivel: %s\n", qPrintable(singleServer->errorString()));
            delete singleServer;
            singleServer = nullptr;
        } else {
            QObject::connect(singleServer, &QLocalServer::newConnection, &app, [singleServer, &mainWindow]() {
                while (QLocalSocket *conn = singleServer->nextPendingConnection()) {
                    conn->readAll();
                    conn->disconnectFromServer();
                    conn->deleteLater();
                }
                if (mainWindow) {
                    if (mainWindow->visibility() == QWindow::Minimized)
                        mainWindow->showNormal();
                    else if (!mainWindow->isVisible())
                        mainWindow->show();
                    mainWindow->raise();
                    mainWindow->requestActivate();
                }
            });
        }
    }

    Backend backend;
    Theme theme;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("backend"), &backend);
    engine.rootContext()->setContextProperty(QStringLiteral("theme"), &theme);
    QObject::connect(&engine, &QQmlApplicationEngine::warnings, &app, [](const QList<QQmlError> &warnings) {
        for (const auto &w : warnings)
            fprintf(stderr, "QML: %s\n", qPrintable(w.toString()));
    });
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [](const QUrl &url) {
        fprintf(stderr, "falha ao criar objeto raiz: %s\n", qPrintable(url.toString()));
        QCoreApplication::exit(3);
    });

    const QString qml = backend.root() + QStringLiteral("/ui/qml/Main.qml");
    if (!QFileInfo::exists(qml)) {
        fprintf(stderr, "Main.qml nao encontrado em %s\n", qPrintable(qml));
        return 1;
    }
    engine.load(QUrl::fromLocalFile(qml));
    if (engine.rootObjects().isEmpty()) {
        fprintf(stderr, "falha ao carregar a interface\n");
        return 1;
    }
    mainWindow = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());

    if (!shotPath.isEmpty()) {
        QQuickWindow *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
        QTimer::singleShot(1200, &app, [window, page, tab, openManual, mtab, shotPath, sizeW, sizeH, &app]() {
            if (window) {
                if (sizeW > 0 && sizeH > 0)
                    window->resize(sizeW, sizeH);
                if (page > 0) {
                    window->setProperty("currentPage", page);
                }
                if (tab > 0) {
                    window->setProperty("notebookTab", tab);
                }
                if (page > 0 || tab > 0) {
                    QCoreApplication::processEvents();
                }
                if (openManual) {
                    QMetaObject::invokeMethod(window, "prepareManualDialog");
                    if (mtab >= 0) {
                        window->setProperty("manualTab", mtab);
                        QCoreApplication::processEvents();
                    }
                }
                QTimer::singleShot((page > 0 || tab > 0 || openManual) ? 1400 : 200, &app, [window, shotPath, &app]() {
                    if (window) {
                        const QImage img = window->grabWindow();
                        const bool ok = !img.isNull() && img.save(shotPath);
                        fprintf(stderr, "screenshot %s: %s (%dx%d)\n", ok ? "OK" : "FALHOU",
                                qPrintable(shotPath), img.width(), img.height());
                    }
                    app.quit();
                });
            } else {
                app.quit();
            }
        });
    } else if (smoke) {
        QTimer::singleShot(3000, &app, [&app]() {
            fprintf(stderr, "SMOKE_OK\n");
            app.quit();
        });
    }
    return app.exec();
}
