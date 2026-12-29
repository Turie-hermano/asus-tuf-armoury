#pragma once

#include <QObject>
#include <QString>

// Paleta visual do aplicativo. O tema padrão reproduz exatamente o visual
// escuro âmbar original; o usuário pode trocar fundo, texto e detalhes na
// página Utilidades > Aparência. As cores derivadas (painéis, bordas, estados
// e textos secundários) são calculadas a partir dessas três cores e salvas em
// ~/.config/asustuf/asustuf-control.conf.
class Theme : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString bg READ bg NOTIFY changed)
    Q_PROPERTY(QString text READ text NOTIFY changed)
    Q_PROPERTY(QString accent READ accent NOTIFY changed)
    Q_PROPERTY(bool isDefault READ isDefault NOTIFY changed)

    // Superfícies
    Q_PROPERTY(QString panel READ panel NOTIFY changed)
    Q_PROPERTY(QString panel2 READ panel2 NOTIFY changed)
    Q_PROPERTY(QString surfaceLow READ surfaceLow NOTIFY changed)
    Q_PROPERTY(QString surfaceHover READ surfaceHover NOTIFY changed)
    Q_PROPERTY(QString surfaceHover2 READ surfaceHover2 NOTIFY changed)
    Q_PROPERTY(QString surfaceHover3 READ surfaceHover3 NOTIFY changed)
    Q_PROPERTY(QString sunken READ sunken NOTIFY changed)
    Q_PROPERTY(QString well READ well NOTIFY changed)
    Q_PROPERTY(QString input READ input NOTIFY changed)
    Q_PROPERTY(QString screen READ screen NOTIFY changed)
    Q_PROPERTY(QString screenFrame READ screenFrame NOTIFY changed)
    Q_PROPERTY(QString node READ node NOTIFY changed)
    Q_PROPERTY(QString line READ line NOTIFY changed)
    Q_PROPERTY(QString lineSoft READ lineSoft NOTIFY changed)
    Q_PROPERTY(QString lineStrong READ lineStrong NOTIFY changed)
    Q_PROPERTY(QString border READ border NOTIFY changed)
    Q_PROPERTY(QString borderSoft READ borderSoft NOTIFY changed)
    Q_PROPERTY(QString cardBorder READ cardBorder NOTIFY changed)
    Q_PROPERTY(QString borderHover READ borderHover NOTIFY changed)
    Q_PROPERTY(QString borderStrong READ borderStrong NOTIFY changed)
    Q_PROPERTY(QString borderBright READ borderBright NOTIFY changed)
    Q_PROPERTY(QString borderHover2 READ borderHover2 NOTIFY changed)

    // Textos
    Q_PROPERTY(QString textStrong READ textStrong NOTIFY changed)
    Q_PROPERTY(QString textNear READ textNear NOTIFY changed)
    Q_PROPERTY(QString textIcon READ textIcon NOTIFY changed)
    Q_PROPERTY(QString text2 READ text2 NOTIFY changed)
    Q_PROPERTY(QString textSoft READ textSoft NOTIFY changed)
    Q_PROPERTY(QString textDim READ textDim NOTIFY changed)
    Q_PROPERTY(QString muted READ muted NOTIFY changed)
    Q_PROPERTY(QString textFaint READ textFaint NOTIFY changed)
    Q_PROPERTY(QString textDisabled READ textDisabled NOTIFY changed)
    Q_PROPERTY(QString textPlaceholder READ textPlaceholder NOTIFY changed)
    Q_PROPERTY(QString onAccent READ onAccent NOTIFY changed)

    // Detalhes (acento)
    Q_PROPERTY(QString accentOn READ accentOn NOTIFY changed)
    Q_PROPERTY(QString accentHover READ accentHover NOTIFY changed)
    Q_PROPERTY(QString accentDown READ accentDown NOTIFY changed)
    Q_PROPERTY(QString accentBorder READ accentBorder NOTIFY changed)
    Q_PROPERTY(QString accentDeep READ accentDeep NOTIFY changed)
    Q_PROPERTY(QString accentSelected READ accentSelected NOTIFY changed)
    Q_PROPERTY(QString accentSelectedBorder READ accentSelectedBorder NOTIFY changed)
    Q_PROPERTY(QString accentWash READ accentWash NOTIFY changed)
    Q_PROPERTY(QString accentWashStrong READ accentWashStrong NOTIFY changed)
    Q_PROPERTY(QString accentWashToast READ accentWashToast NOTIFY changed)
    Q_PROPERTY(QString accentWashButton READ accentWashButton NOTIFY changed)
    Q_PROPERTY(QString accentWashHover READ accentWashHover NOTIFY changed)
    Q_PROPERTY(QString accentWashDown READ accentWashDown NOTIFY changed)
    Q_PROPERTY(QString accentTrack READ accentTrack NOTIFY changed)
    Q_PROPERTY(QString accentAlpha16 READ accentAlpha16 NOTIFY changed)
    Q_PROPERTY(QString accentAlpha30 READ accentAlpha30 NOTIFY changed)
    Q_PROPERTY(QString accentAlpha10 READ accentAlpha10 NOTIFY changed)

    // Semânticas fixas
    Q_PROPERTY(QString focus READ focus CONSTANT)
    Q_PROPERTY(QString red READ red CONSTANT)
    Q_PROPERTY(QString green READ green CONSTANT)
    Q_PROPERTY(QString dangerText READ dangerText CONSTANT)
    Q_PROPERTY(QString errorBg READ errorBg CONSTANT)
    Q_PROPERTY(QString errorBorder READ errorBorder CONSTANT)
    Q_PROPERTY(QString errorText READ errorText CONSTANT)
    Q_PROPERTY(QString white READ white CONSTANT)

public:
    explicit Theme(QObject *parent = nullptr);

    QString bg() const { return m_bg; }
    QString text() const { return m_text; }
    QString accent() const { return m_accent; }
    bool isDefault() const;

    QString panel() const;
    QString panel2() const;
    QString surfaceLow() const;
    QString surfaceHover() const;
    QString surfaceHover2() const;
    QString surfaceHover3() const;
    QString sunken() const;
    QString well() const;
    QString input() const;
    QString screen() const;
    QString screenFrame() const;
    QString node() const;
    QString line() const;
    QString lineSoft() const;
    QString lineStrong() const;
    QString border() const;
    QString borderSoft() const;
    QString cardBorder() const;
    QString borderHover() const;
    QString borderStrong() const;
    QString borderBright() const;
    QString borderHover2() const;

    QString textStrong() const;
    QString textNear() const;
    QString textIcon() const;
    QString text2() const;
    QString textSoft() const;
    QString textDim() const;
    QString muted() const;
    QString textFaint() const;
    QString textDisabled() const;
    QString textPlaceholder() const;
    QString onAccent() const;

    QString accentOn() const;
    QString accentHover() const;
    QString accentDown() const;
    QString accentBorder() const;
    QString accentDeep() const;
    QString accentSelected() const;
    QString accentSelectedBorder() const;
    QString accentWash() const;
    QString accentWashStrong() const;
    QString accentWashToast() const;
    QString accentWashButton() const;
    QString accentWashHover() const;
    QString accentWashDown() const;
    QString accentTrack() const;
    QString accentAlpha16() const;
    QString accentAlpha30() const;
    QString accentAlpha10() const;

    QString focus() const { return QStringLiteral("#00D7F2"); }
    QString red() const { return QStringLiteral("#F05A62"); }
    QString green() const { return QStringLiteral("#42C77A"); }
    QString dangerText() const { return QStringLiteral("#FFD08A"); }
    QString errorBg() const { return QStringLiteral("#2A1616"); }
    QString errorBorder() const { return QStringLiteral("#7A3B42"); }
    QString errorText() const { return QStringLiteral("#FFD1D1"); }
    QString white() const { return QStringLiteral("#FFFFFF"); }

    // Aplica e salva as três cores-base (hex #RRGGBB). Cores inválidas são ignoradas.
    Q_INVOKABLE bool setColors(const QString &bg, const QString &text, const QString &accent);
    // Pré-visualiza sem gravar (usado enquanto o usuário arrasta os controles).
    Q_INVOKABLE bool previewColors(const QString &bg, const QString &text, const QString &accent);
    Q_INVOKABLE void commitColors();
    Q_INVOKABLE void resetColors();

signals:
    void changed();

private:
    bool isLightBg() const;
    QString surface(int delta) const;
    QString edge(int delta) const;
    QString textBlend(double factor) const;
    QString accentTone(double bgMix, double blackMix, double whiteMix) const;
    bool defaultAccent() const;
    bool defaultBg() const;
    void load();
    void save();

    QString m_bg;
    QString m_text;
    QString m_accent;
};
