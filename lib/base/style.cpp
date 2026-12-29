/* font styles */

#include <QAction>
#include <QApplication>
#include <QPalette>
#include <QRegularExpression>
#include <QSettings>
#include <QSaveFile>
#include <QStyleHints>
#include <QSyntaxHighlighter>
#include <QTemporaryFile>
#include <QToolBar>

#include "base.h"
#include "state.h"

struct StyleDef {
  const char *key;
  Style Config::*style;
  const char *light;
  const char *dark;
};

// The colors are based on Selenized by Jan Warchol, with one for each part of
// speech as in Juno. Adverbs and conjunctions are mostly single thin characters,
// therefore bold for light. Adverbs are blue there, dark cyan looks almost black.
static const StyleDef styledefs[]= {
  {"Edit/fore", &Config::EditFore, "0 0 0", "201 211 212"},
  {"Edit/back", &Config::EditBack, "251 243 219", "26 36 40"},
  {"Edit/high", &Config::EditHigh, "255 251 240", "37 52 58"},
  {"Edit/selt", &Config::EditSelt, "0 0 0", "201 211 212"},
  {"Edit/selb", &Config::EditSelb, "242 216 132", "56 80 90"},

  {"Term/fore", &Config::TermFore, "0 0 0", "201 211 212"},
  {"Term/back", &Config::TermBack, "251 243 219", "26 36 40"},
  {"Term/high", &Config::TermHigh, "255 251 240", "37 52 58"},
  {"Term/selt", &Config::TermSelt, "0 0 0", "201 211 212"},
  {"Term/selb", &Config::TermSelb, "242 216 132", "56 80 90"},

  {"View/fore", &Config::ViewFore, "0 0 0", "201 211 212"},
  {"View/back", &Config::ViewBack, "251 243 219", "26 36 40"},
  {"View/high", &Config::ViewHigh, "255 251 240", "37 52 58"},
  {"View/selt", &Config::ViewSelt, "0 0 0", "201 211 212"},
  {"View/selb", &Config::ViewSelb, "242 216 132", "56 80 90"},

  {"Class/adverb", &Config::adverbStyle, "0 70 240 bold", "64 198 184"},
  {"Class/comment", &Config::commentStyle, "95 103 100 italic", "139 153 156 italic"},
  {"Class/conjunction", &Config::conjunctionStyle, "57 118 0 bold", "129 197 68"},
  {"Class/control", &Config::controlStyle, "155 65 1", "254 154 98"},
  {"Class/function", &Config::functionStyle, "107 72 169", "198 162 255"},
  {"Class/noun", &Config::nounStyle, "166 34 120", "254 142 205"},
  {"Class/noundef", &Config::noundefStyle, "166 34 120", "254 142 205"},
  {"Class/number", &Config::numberStyle, "166 34 120", "254 142 205"},
  {"Class/string", &Config::stringStyle, "166 34 120", "254 142 205"},
  {"Class/verb", &Config::verbStyle, "107 72 169", "198 162 255"},
};

// light, dark
static const char *bracketBack[] = {"195 219 151", "54 84 44"};
static const char *bracketFore = "default";
static const char *bracketMiss[] = {"251 184 166", "115 52 53"};
static const char *bracketDocumentation =
  "# Bracket definitions are:\n"
  "#  back = background color of matching words, e.g. ( ) or if. end.\n"
  "#  fore = text color of matching words, or default\n"
  "#  miss = background color of a word without a match\n";

Config::Config()
{
  BracketBack.set(bracketBack[0]);
  BracketMiss.set(bracketMiss[0]);
  BracketDefaultFore=true;
  ColorScheme="system";
  Dark=false;
}

// Keep Bracket last without letting QSettings reorder the other sections.
static QString bracketSection(const QString &back, const QString &fore, const QString &miss)
{
  return QString("[Bracket]\nback=%1\nfore=%2\nmiss=%3\n").arg(back).arg(fore).arg(miss);
}

// ---------------------------------------------------------------------
QString Config::stylefile()
{
  return Dark ? "styledark.cfg" : "style.cfg";
}

// ---------------------------------------------------------------------
// reads and updates the style file for light or dark
void Config::initstyle()
{
  QString f=ConfigPath.filePath(stylefile());
  QSettings *s=new QSettings(f,QSettings::IniFormat);
  QString h,t,w;

  for (const StyleDef &d : styledefs)
    (this->*d.style).set(s->value(d.key,Dark ? d.dark : d.light).toString());

  BracketBack.set(s->value("Bracket/back",bracketBack[Dark]).toString());
  QString fore=s->value("Bracket/fore",bracketFore).toString();
  BracketDefaultFore=(fore.trimmed().toLower()=="default");
  if (!BracketDefaultFore) BracketFore.set(fore);
  BracketMiss.set(s->value("Bracket/miss",bracketMiss[Dark]).toString());

  if (s->allKeys().contains("View/fore")) {
    // Existing style.cfg headers use # comments, which QSettings may
    // report as a format error even when the style values are readable.
    bool addBracket=!s->childGroups().contains("Bracket");
    delete s;
    // Leave existing bracket settings and user-edited comments untouched.
    if (!addBracket) return;

    QFile file(f);
    if (!file.open(QIODevice::ReadOnly)) {
      qWarning("Could not read the style file");
      return;
    }
    QByteArray data=file.readAll();
    if (file.error()!=QFile::NoError || data.isEmpty()) {
      qWarning("Could not read the style file");
      return;
    }
    file.close();
    const QByteArray eol=data.contains("\r\n") ? "\r\n" : "\n";
    if (!data.contains("# Bracket definitions are:")) {
      QByteArray documentation(bracketDocumentation);
      if (eol=="\r\n") documentation.replace("\n",eol);
      const QByteArray marker=eol+"#  selt = selection text color"+eol;
      auto pos=data.indexOf(marker);
      if (pos>=0)
        data.insert(pos+marker.size(),"#"+eol+documentation);
      else {
        // A custom header may not contain the standard style definitions.
        int start=data.startsWith("\xEF\xBB\xBF") ? 3 : 0;
        data.insert(start,documentation+eol);
      }
    }

    // Append once, with exactly one blank line before the new section.
    while (!data.isEmpty()) {
      auto start=data.lastIndexOf('\n')+1;
      if (!data.mid(start).trimmed().isEmpty()) break;
      if (start==0) {
        data.clear();
        break;
      }
      data.truncate(start-1);
      if (data.endsWith('\r')) data.chop(1);
    }
    QByteArray section=bracketSection(bracketBack[Dark],bracketFore,bracketMiss[Dark]).toUtf8();
    if (eol=="\r\n") section.replace("\n",eol);
    data+=eol+eol+section;

    QSaveFile output(f);
    if (!output.open(QIODevice::WriteOnly) ||
        output.write(data)!=data.size() || !output.commit())
      qWarning("Could not update the style file");
    return;
  }

  delete s;
#ifdef _WIN32
  QFile temp(ConfigPath.filePath("style.cfg.0"));
#else
  QTemporaryFile temp;
  std::ignore = temp.open();
  temp.close();
#endif
  s=new QSettings(temp.fileName(),QSettings::IniFormat);
  for (const StyleDef &d : styledefs)
    s->setValue(d.key,(this->*d.style).read());

  s->sync();
  delete s;
#ifdef _WIN32
  t=cfread(ConfigPath.filePath("style.cfg.0"));
#else
  t=cfread(temp.fileName());
#endif
  h="# Qt Styles config\n"
    "# This file is read and written by the Qt IDE.\n"
    "# Make changes in the same format as the original.\n"
    "#\n"
    "# style.cfg has the styles for light, styledark.cfg for dark.\n"
    "#\n"
    "# Each style has rgb color values (0-255), optionally\n"
    "# followed by bold or italic, e.g.\n"
    "#  verb=0 128 128 bold\n"
    "#\n"
    "# Edit/Term/View definitions are:\n"
    "#  fore = text color\n"
    "#  back = default background color\n"
    "#  high = edit-line background color\n"
    "#  selb = selection background color\n"
    "#  selt = selection text color\n"
    "#\n"
    ;
  cfwrite(f,h + QString::fromLatin1(bracketDocumentation) + "\n" +
          t.trimmed() + "\n\n" +
          bracketSection(BracketBack.read(),BracketDefaultFore
                         ? QString("default") : BracketFore.read(),BracketMiss.read()));
}

// ---------------------------------------------------------------------
// Color scheme
//
// ColorScheme is system, light or dark, and Dark is the result. The windows,
// menus and forms are colored by Qt, and Term and the editors by the style file
// for light or dark. These connect to stylechanged to change their colors.

// ---------------------------------------------------------------------
// if the system is dark
static bool systemdark()
{
#ifdef QT65
  Qt::ColorScheme s=QGuiApplication::styleHints()->colorScheme();
  if (s!=Qt::ColorScheme::Unknown) return s==Qt::ColorScheme::Dark;
#endif
  return QGuiApplication::palette().color(QPalette::Window).lightness()<128;
}

// ---------------------------------------------------------------------
void Config::initscheme()
{
#ifdef QT65
  // queued, since Qt changes its colors after the signal
  connect(QGuiApplication::styleHints(),&QStyleHints::colorSchemeChanged,this,&Config::updatescheme,
          Qt::ConnectionType(Qt::QueuedConnection|Qt::UniqueConnection));
#endif
  setscheme(ColorScheme);
}

// ---------------------------------------------------------------------
// s is system, light or dark
void Config::setscheme(QString s)
{
  bool dark=s=="dark";
  bool light=s=="light";
  bool done=false;   // if Qt colors the windows. Not all Linux desktops support it
  ColorScheme=dark || light ? s : "system";

#ifdef QT68
  QStyleHints *h=QGuiApplication::styleHints();
  h->setColorScheme(dark ? Qt::ColorScheme::Dark :
                    light ? Qt::ColorScheme::Light : Qt::ColorScheme::Unknown);
  done=h->colorScheme()!=Qt::ColorScheme::Unknown;
#endif

  if (!done) {
    QPalette p;   // for system
    if (dark) {
      p=QPalette(QColor("#3c3c3c"),QColor("#2b2b2b"));
      p.setColor(QPalette::Base,QColor("#222222"));
      p.setColor(QPalette::Highlight,QColor("#006296"));
      p.setColor(QPalette::Link,QColor("#87afff"));
    } else if (light) {
      p=QPalette(QColor("#efefef"));
      p.setColor(QPalette::Highlight,QColor("#308cc6"));
    }
    QApplication::setPalette(p);
  }
  updatescheme();
}

// ---------------------------------------------------------------------
void Config::updatescheme()
{
  bool b=ColorScheme=="system" ? systemdark() : ColorScheme=="dark";
  if (b==Dark) return;
  Dark=b;
  if (!NoProfile) initstyle();
  emit stylechanged();
}

// ---------------------------------------------------------------------
// save the scheme in qtide.cfg, and leave the rest of the file as it is
void Config::savescheme()
{
  QString f=ConfigPath.filePath("qtide.cfg");
  QString t="ColorScheme="+ColorScheme;
  QStringList s=cfread(f).split('\n');
  int n=s.indexOf(QRegularExpression("^ColorScheme=.*"));
  if (n>=0)
    s[n]=t;
  else {
    n=s.indexOf(QRegularExpression("^\\[Session\\].*"));
    if (n<0) return;
    s.insert(n+1,t);
  }
  cfwrite(f,s.join('\n'));
}

// ---------------------------------------------------------------------
// set the colors of a text window
void setcolors(QWidget *w, const Style &fore, const Style &back, const Style &selt, const Style &selb)
{
  QPalette p=w->palette();
  p.setColor(QPalette::Text,fore.color);
  p.setColor(QPalette::Base,back.color);
  p.setColor(QPalette::HighlightedText,selt.color);
  p.setColor(QPalette::Highlight,selb.color);
  w->setPalette(p);
}

// ---------------------------------------------------------------------
// replace the highlighter, so that it uses the current styles
void sethighlighter(QSyntaxHighlighter *(*highlighter)(QTextDocument *), QTextDocument *d)
{
  delete d->findChild<QSyntaxHighlighter *>();
  highlighter(d);
}

// ---------------------------------------------------------------------
// set an icon that changes with the scheme. The name f ends with -light.svg or
// -dark.svg, and stands for both files if there are two
void setschemeicon(QAction *a, QString f)
{
  auto set=[=]() {
    QString t=f;
    t.replace(QRegularExpression("-(light|dark)\\.svg$"),config.Dark ? "-dark.svg" : "-light.svg");
    a->setIcon(QIcon(QFile::exists(t) ? t : f));
  };
  set();
  QObject::connect(&config,&Config::stylechanged,a,set);
}

// ---------------------------------------------------------------------
// animate tool bar buttons on hover and select for macOS
// (a style sheet for the application would reset palettes and fonts of other
// widgets when it changes)
void toolbarstyle(QToolBar *t)
{
#if defined(QT68) && defined(__APPLE__) && !defined(Q_OS_IOS)
  auto set=[=]() {
    t->setStyleSheet(QString(
        "QToolBar {background-color: palette(window); border: none}"
        "QToolButton:checked, QToolButton:selected, QToolButton:hover {"
        "background-color: %1;"
        "border: 1px solid %1;"
        "border-radius: 6 px;"
        "}").arg(config.Dark ? "#555555" : "#cccccc"));
  };
  set();
  QObject::connect(&config,&Config::stylechanged,t,set);
#else
  Q_UNUSED(t);
#endif
}

// ---------------------------------------------------------------------
Style::Style()
{
  color=QColor(0,0,0);

  italic=false;
  weight=QFont::Normal;
}

// ---------------------------------------------------------------------
QString Style::read()
{
  QString r=QString::number(color.red()) + " "
            + QString::number(color.green()) + " "
            + QString::number(color.blue());

  if (weight==QFont::Bold)
    r+=" bold";

  if (italic)
    r+=" italic";
  return r;
}

// ---------------------------------------------------------------------
void Style::set(QString s)
{
  QStringList p=s.toLower().split(" ",_SkipEmptyParts);

  if (p.contains("bold")) {
    weight=QFont::Bold;
    p.removeAll("bold");
  } else
    weight=QFont::Normal;

  italic=p.contains("italic");
  p.removeAll("italic");

  if (p.size()!=3) {
    info("Style","Invalid style setting: " + s);
    return;
  }
  color=QColor(p.at(0).toInt(),p.at(1).toInt(),p.at(2).toInt());
}
