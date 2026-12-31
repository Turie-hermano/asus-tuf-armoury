#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

class Backend : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString root READ root CONSTANT)
    Q_PROPERTY(bool iconsOriginalAvailable READ iconsOriginalAvailable CONSTANT)
    Q_PROPERTY(bool isFlatpak READ isFlatpak CONSTANT)
public:
    explicit Backend(QObject *parent = nullptr);
    QString root() const { return m_root; }
    bool iconsOriginalAvailable() const;
    bool isFlatpak() const;
    Q_INVOKABLE QString installHostBackend();
    Q_INVOKABLE QString installAudioEffects();

    Q_INVOKABLE QString status();
    Q_INVOKABLE QString monitoring();
    Q_INVOKABLE QString audio();
    Q_INVOKABLE QString checkWake();
    Q_INVOKABLE QString checkUpdates();
    Q_INVOKABLE QString gamevisualModes();
    Q_INVOKABLE QString gamevisualProfile(const QString &id);
    Q_INVOKABLE QString applyGameVisual(const QString &mode, const QString &tradeoff);
    Q_INVOKABLE QString revertGameVisual();
    Q_INVOKABLE QString loadAudioPreset(const QString &preset);
    Q_INVOKABLE QString setAudioBypass(bool bypass);
    Q_INVOKABLE QString runHelper(const QStringList &args);
    Q_INVOKABLE QString runMuxAgent(const QStringList &args);
    Q_INVOKABLE QString openLogs();
    Q_INVOKABLE QString setDisplayRefresh(const QString &target);
    Q_INVOKABLE QString applyEcoRefresh();
    Q_INVOKABLE QString memoryProcesses();
    Q_INVOKABLE QString gpuProcesses();
    Q_INVOKABLE QString releaseProcesses(const QString &pidsCsv);
    Q_INVOKABLE QString setTouchpad(bool enabled);
    Q_INVOKABLE QString installedGames();
    Q_INVOKABLE QString addedGames();
    Q_INVOKABLE QString saveAddedGames(const QString &json);
    Q_INVOKABLE QString detectAddedGames();

private:
    QString callDaemon(const QString &method, const QVariantList &args, int timeoutMs = 30000);
    QString errorJson(const QString &message) const;
    QString m_root;
};
