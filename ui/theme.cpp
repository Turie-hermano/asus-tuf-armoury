#include "theme.h"

#include <QColor>
#include <QSettings>

namespace {

const QString kDefaultBg = QStringLiteral("#101010");
const QString kDefaultText = QStringLiteral("#F2F2F2");
const QString kDefaultAccent = QStringLiteral("#FFB000");

QColor normalized(const QString &hex, const QColor &fallback)
{
    QColor c(hex.trimmed());
    if (!c.isValid())
        return fallback;
    return QColor(c.red(), c.green(), c.blue());
}

QString hexOf(const QColor &c)
{
    return c.name(QColor::HexRgb).toUpper();
}

QColor mixColor(const QColor &a, const QColor &b, double t)
{
    t = qBound(0.0, t, 1.0);
    return QColor(
        qRound(a.red() * (1.0 - t) + b.red() * t),
        qRound(a.green() * (1.0 - t) + b.green() * t),
        qRound(a.blue() * (1.0 - t) + b.blue() * t));
}

QColor shiftColor(const QColor &c, int delta)
{
    return QColor(
        qBound(0, c.red() + delta, 255),
        qBound(0, c.green() + delta, 255),
        qBound(0, c.blue() + delta, 255));
}

double luma(const QColor &c)
{
    return 0.299 * c.red() + 0.587 * c.green() + 0.114 * c.blue();
}

} // namespace

Theme::Theme(QObject *parent)
    : QObject(parent)
{
    load();
}

bool Theme::isDefault() const
{
    return defaultBg() && m_text.compare(kDefaultText, Qt::CaseInsensitive) == 0
        && defaultAccent();
}

bool Theme::defaultBg() const
{
    return m_bg.compare(kDefaultBg, Qt::CaseInsensitive) == 0;
}

bool Theme::defaultAccent() const
{
    return m_accent.compare(kDefaultAccent, Qt::CaseInsensitive) == 0;
}

bool Theme::isLightBg() const
{
    return luma(QColor(m_bg)) >= 150.0;
}

QString Theme::surface(int delta) const
{
    const QColor base(m_bg);
    if (isLightBg()) {
        // Tema claro: painéis um pouco mais claros que o fundo.
        const double t = qMin(0.9, delta / 68.0);
        return hexOf(mixColor(base, QColor(Qt::white), t));
    }
    return hexOf(shiftColor(base, delta));
}

QString Theme::edge(int delta) const
{
    const QColor base(m_bg);
    if (isLightBg()) {
        const double t = qMin(0.85, delta / 150.0);
        return hexOf(mixColor(base, QColor(Qt::black), t));
    }
    return hexOf(shiftColor(base, delta));
}

QString Theme::textBlend(double factor) const
{
    return hexOf(mixColor(QColor(m_bg), QColor(m_text), factor));
}

QString Theme::accentTone(double bgMix, double blackMix, double whiteMix) const
{
    QColor c(m_accent);
    if (bgMix > 0.0)
        c = mixColor(c, QColor(m_bg), bgMix);
    if (blackMix > 0.0)
        c = mixColor(c, QColor(Qt::black), blackMix);
    if (whiteMix > 0.0)
        c = mixColor(c, QColor(Qt::white), whiteMix);
    return hexOf(c);
}

QString Theme::panel() const { return surface(8); }
QString Theme::panel2() const { return surface(16); }
QString Theme::surfaceLow() const { return surface(5); }
QString Theme::surfaceHover() const { return surface(11); }
QString Theme::surfaceHover2() const { return surface(13); }
QString Theme::surfaceHover3() const { return surface(19); }
QString Theme::sunken() const
{
    if (!isLightBg())
        return hexOf(shiftColor(QColor(m_bg), -6));
    return hexOf(mixColor(QColor(m_bg), QColor(Qt::black), 0.05));
}
QString Theme::well() const
{
    if (!isLightBg())
        return hexOf(shiftColor(QColor(m_bg), -3));
    return hexOf(mixColor(QColor(m_bg), QColor(Qt::black), 0.035));
}
QString Theme::input() const
{
    if (!isLightBg())
        return hexOf(shiftColor(QColor(m_bg), 1));
    return hexOf(mixColor(QColor(m_bg), QColor(Qt::white), 0.85));
}
QString Theme::screen() const { return QStringLiteral("#0B0B0B"); }
QString Theme::screenFrame() const { return QStringLiteral("#141414"); }
QString Theme::node() const { return surface(6); }
QString Theme::line() const { return edge(15); }
QString Theme::lineSoft() const { return edge(20); }
QString Theme::lineStrong() const { return edge(26); }
QString Theme::border() const { return edge(30); }
QString Theme::borderSoft() const { return edge(22); }
QString Theme::cardBorder() const { return edge(27); }
QString Theme::borderHover() const { return edge(42); }
QString Theme::borderStrong() const { return edge(58); }
QString Theme::borderBright() const { return edge(69); }
QString Theme::borderHover2() const { return edge(102); }

// Fatores calibrados para que o tema padrão (#101010 / #F2F2F2) reproduza
// exatamente os cinzas do visual original.
QString Theme::textStrong() const { return textBlend(0.95575); }       // #E8E8E8
QString Theme::textNear() const { return textBlend(0.88496); }         // #D8D8D8
QString Theme::textIcon() const { return textBlend(0.81416); }         // #C8C8C8
QString Theme::text2() const { return textBlend(0.74336); }            // #B8B8B8
QString Theme::textSoft() const { return textBlend(0.67257); }         // #A8A8A8
QString Theme::textDim() const { return textBlend(0.53982); }          // #8A8A8A
QString Theme::muted() const { return textBlend(0.51770); }            // #858585
QString Theme::textFaint() const { return textBlend(0.45575); }        // #777777
QString Theme::textDisabled() const { return textBlend(0.42035); }     // #6F6F6F
QString Theme::textPlaceholder() const { return textBlend(0.33628); }  // #5C5C5C
QString Theme::onAccent() const
{
    if (defaultAccent())
        return QStringLiteral("#141414");
    return luma(QColor(m_accent)) > 145.0 ? QStringLiteral("#141414") : QStringLiteral("#FFFFFF");
}

QString Theme::accentOn() const
{
    if (defaultAccent())
        return QStringLiteral("#FF9E1B");
    return isLightBg() ? accentTone(0.0, 0.06, 0.0) : accentTone(0.06, 0.0, 0.0);
}
QString Theme::accentHover() const
{
    if (defaultAccent())
        return QStringLiteral("#FFC23A");
    return accentTone(0.0, 0.0, 0.14);
}
QString Theme::accentDown() const
{
    if (defaultAccent())
        return QStringLiteral("#D99400");
    return accentTone(0.0, 0.15, 0.0);
}
QString Theme::accentBorder() const
{
    if (defaultAccent())
        return QStringLiteral("#C9861A");
    return isLightBg() ? accentTone(0.0, 0.25, 0.0) : accentTone(0.22, 0.0, 0.0);
}
QString Theme::accentDeep() const
{
    if (defaultAccent())
        return QStringLiteral("#A66A16");
    return isLightBg() ? accentTone(0.0, 0.40, 0.0) : accentTone(0.38, 0.0, 0.0);
}
QString Theme::accentSelected() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#221C15");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.16 : 0.085));
}
QString Theme::accentSelectedBorder() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#3A2C17");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.30 : 0.22));
}
QString Theme::accentWash() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#1E1912");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.11 : 0.065));
}
QString Theme::accentWashStrong() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#201A12");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.13 : 0.085));
}
QString Theme::accentWashToast() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#1D1911");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.07 : 0.045));
}
QString Theme::accentWashButton() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#1F1912");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.10 : 0.06));
}
QString Theme::accentWashHover() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#2A2013");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.17 : 0.13));
}
QString Theme::accentWashDown() const
{
    if (defaultBg() && defaultAccent())
        return QStringLiteral("#14110D");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), isLightBg() ? 0.04 : 0.03));
}
QString Theme::accentTrack() const
{
    if (defaultAccent())
        return QStringLiteral("#4A463E");
    return hexOf(mixColor(QColor(m_bg), QColor(m_accent), 0.28));
}
QString Theme::accentAlpha16() const
{
    const QColor c(m_accent);
    return QStringLiteral("rgba(%1,%2,%3,0.16)").arg(c.red()).arg(c.green()).arg(c.blue());
}
QString Theme::accentAlpha30() const
{
    const QColor c(m_accent);
    return QStringLiteral("rgba(%1,%2,%3,0.30)").arg(c.red()).arg(c.green()).arg(c.blue());
}
QString Theme::accentAlpha10() const
{
    const QColor c(m_accent);
    return QStringLiteral("rgba(%1,%2,%3,0.10)").arg(c.red()).arg(c.green()).arg(c.blue());
}

void Theme::load()
{
    QSettings s;
    s.beginGroup(QStringLiteral("appearance"));
    m_bg = hexOf(normalized(s.value(QStringLiteral("bg"), kDefaultBg).toString(), QColor(kDefaultBg)));
    m_text = hexOf(normalized(s.value(QStringLiteral("text"), kDefaultText).toString(), QColor(kDefaultText)));
    m_accent = hexOf(normalized(s.value(QStringLiteral("accent"), kDefaultAccent).toString(), QColor(kDefaultAccent)));
}

void Theme::save()
{
    QSettings s;
    s.beginGroup(QStringLiteral("appearance"));
    s.setValue(QStringLiteral("bg"), m_bg);
    s.setValue(QStringLiteral("text"), m_text);
    s.setValue(QStringLiteral("accent"), m_accent);
}

bool Theme::previewColors(const QString &bg, const QString &text, const QString &accent)
{
    const QString nbg = hexOf(normalized(bg, QColor(m_bg)));
    const QString ntext = hexOf(normalized(text, QColor(m_text)));
    const QString naccent = hexOf(normalized(accent, QColor(m_accent)));
    if (nbg == m_bg && ntext == m_text && naccent == m_accent)
        return true;
    m_bg = nbg;
    m_text = ntext;
    m_accent = naccent;
    emit changed();
    return true;
}

void Theme::commitColors()
{
    save();
}

bool Theme::setColors(const QString &bg, const QString &text, const QString &accent)
{
    previewColors(bg, text, accent);
    save();
    return true;
}

void Theme::resetColors()
{
    setColors(kDefaultBg, kDefaultText, kDefaultAccent);
}
