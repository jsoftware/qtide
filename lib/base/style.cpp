/* font styles */

#include <QApplication>
#include <QSettings>
#include <QSaveFile>
#include <QTemporaryFile>

#include "base.h"
#include "state.h"

static const char *bracketBack = "200 235 200";
static const char *bracketFore = "default";
static const char *bracketDocumentation =
    "# Bracket definitions are:\n"
    "#  back = matching parenthesis background color\n"
    "#  fore = matching parenthesis text color, or default\n";

Config::Config()
{
  BracketBack.set(bracketBack);
  BracketDefaultFore=true;
}

// Keep Bracket last without letting QSettings reorder the other sections.
static QString bracketSection(const QString &back, const QString &fore)
{
  return QString("[Bracket]\nback=%1\nfore=%2\n").arg(back).arg(fore);
}

// ---------------------------------------------------------------------
// reads and updates style.cfg file
void Config::initstyle()
{
  QString f=ConfigPath.filePath("style.cfg");
  QSettings *s=new QSettings(f,QSettings::IniFormat);
  QString h,t,w;

  EditFore.set(s->value("Edit/fore","0 0 0").toString());
  EditBack.set(s->value("Edit/back","221 252 222").toString());
  EditHigh.set(s->value("Edit/high","240 240 232").toString());
  EditSelt.set(s->value("Edit/selt","255 255 255").toString());
  EditSelb.set(s->value("Edit/selb","0 162 232").toString());

  BracketBack.set(s->value("Bracket/back",bracketBack).toString());
  QString fore=s->value("Bracket/fore",bracketFore).toString();
  BracketDefaultFore=(fore.trimmed().toLower()=="default");
  if (!BracketDefaultFore) BracketFore.set(fore);

  TermFore.set(s->value("Term/fore","0 0 0").toString());
  TermBack.set(s->value("Term/back","252 252 221").toString());
  TermHigh.set(s->value("Term/high","240 240 232").toString());
  TermSelt.set(s->value("Term/selt","255 255 255").toString());
  TermSelb.set(s->value("Term/selb","0 162 232").toString());

  ViewFore.set(s->value("View/fore","0 0 0").toString());
  ViewBack.set(s->value("View/back","221 252 222").toString());
  ViewHigh.set(s->value("View/high","240 240 232").toString());
  ViewSelt.set(s->value("View/selt","255 255 255").toString());
  ViewSelb.set(s->value("View/selb","0 162 232").toString());

  adverbStyle.set(s->value("Class/adverb","221 68 68").toString());
  commentStyle.set(s->value("Class/comment","136 136 136 italic").toString());
  conjunctionStyle.set(s->value("Class/conjunction","221 153 153").toString());
  controlStyle.set(s->value("Class/control","255 0 0").toString());
  functionStyle.set(s->value("Class/function","0 0 255").toString());
  nounStyle.set(s->value("Class/noun","0 0 255 bold").toString());
  noundefStyle.set(s->value("Class/noundef","0 0 255").toString());
  numberStyle.set(s->value("Class/number","160 32 240").toString());
  stringStyle.set(s->value("Class/string","0 0 255").toString());
  verbStyle.set(s->value("Class/verb","0 153 102").toString());

  if (s->allKeys().contains("View/fore")) {
    // Existing style.cfg headers use # comments, which QSettings may
    // report as a format error even when the style values are readable.
    bool addBracket=!s->childGroups().contains("Bracket");
    delete s;
    // Leave existing bracket settings and user-edited comments untouched.
    if (!addBracket) return;

    QFile file(f);
    if (!file.open(QIODevice::ReadOnly)) {
      qWarning("Could not read style.cfg");
      return;
    }
    QByteArray data=file.readAll();
    if (file.error()!=QFile::NoError || data.isEmpty()) {
      qWarning("Could not read style.cfg");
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
    QByteArray section=bracketSection(bracketBack,bracketFore).toUtf8();
    if (eol=="\r\n") section.replace("\n",eol);
    data+=eol+eol+section;

    QSaveFile output(f);
    if (!output.open(QIODevice::WriteOnly) ||
        output.write(data)!=data.size() || !output.commit())
      qWarning("Could not update style.cfg");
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
  s->setValue("Edit/fore",EditFore.read());
  s->setValue("Edit/back",EditBack.read());
  s->setValue("Edit/high",EditHigh.read());
  s->setValue("Edit/selt",EditSelt.read());
  s->setValue("Edit/selb",EditSelb.read());
  s->setValue("Term/fore",TermFore.read());
  s->setValue("Term/back",TermBack.read());
  s->setValue("Term/high",TermHigh.read());
  s->setValue("Term/selt",TermSelt.read());
  s->setValue("Term/selb",TermSelb.read());
  s->setValue("View/fore",ViewFore.read());
  s->setValue("View/back",ViewBack.read());
  s->setValue("View/high",ViewHigh.read());
  s->setValue("View/selt",ViewSelt.read());
  s->setValue("View/selb",ViewSelb.read());

  s->setValue("Class/adverb",adverbStyle.read());
  s->setValue("Class/comment",commentStyle.read());
  s->setValue("Class/conjunction",conjunctionStyle.read());
  s->setValue("Class/control",controlStyle.read());
  s->setValue("Class/function",functionStyle.read());
  s->setValue("Class/noun",nounStyle.read());
  s->setValue("Class/noundef",noundefStyle.read());
  s->setValue("Class/number",numberStyle.read());
  s->setValue("Class/string",stringStyle.read());
  s->setValue("Class/verb",verbStyle.read());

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
                         ? QString("default") : BracketFore.read()));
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
