#include <QApplication>

#include "base.h"
#include "nedit.h"
#include "state.h"
#include "term.h"
#include "../high/high.h"

// using namespace std;

QMap<QString,QString> Comments;

// ---------------------------------------------------------------------
Nedit::Nedit()
{
  highlighter=highlight;
  type=1;
  pendingReload=false;
  ensureCursorVisible();
  setLineWrapMode(config.LineWrap ?
                  PlainTextEdit::WidgetWidth : PlainTextEdit::NoWrap);
  setFont(config.Font);
  setstyle();
  connect(&config, &Config::stylechanged, this, &Nedit::setstyle);
  connect(this, &QPlainTextEdit::cursorPositionChanged,
          this, &Nedit::matchBrackets);
  connect(this, &QPlainTextEdit::textChanged,
          this, &Nedit::matchBrackets);
}

// ---------------------------------------------------------------------
void Nedit::matchBrackets()
{
  highlightCurrentLine();
  QList<QTextEdit::ExtraSelection> p=highpair(textCursor());
  // in other files, a match may be on another line
  if (p.size()==1 && !fname.endsWith(".ijs")) return;
  setExtraSelections(extraSelections()+p);
}

// ---------------------------------------------------------------------
void Nedit::setstyle()
{
  setcolors(this,config.EditFore,config.EditBack,config.EditSelt,config.EditSelb);
  sethighlighter(highlight,document());
  matchBrackets();
}

// ---------------------------------------------------------------------
QString Nedit::getcomment()
{
  if (Comments.isEmpty()) init_comments();
  QString f=file->fileName();
  int n=f.lastIndexOf('.');
  if (n==-1) return "";
  return Comments[f.mid(n+1)];
}

// ---------------------------------------------------------------------
void Nedit::init_comments()
{
  Comments["ijs"]="NB.";
  Comments["ijt"]="NB.";
  Comments["jproj"]="NB.";
  Comments["k"]="/";
  Comments["q"]="/";
  Comments["R"]="#";
  Comments["sh"]="#";
  Comments["tex"]="#";
}

// ---------------------------------------------------------------------
void Nedit::keyPressEvent(QKeyEvent *e)
{
  Qt::KeyboardModifiers mod = app->keyboardModifiers();
  bool shift = mod.testFlag(Qt::ShiftModifier);
  bool ctrl = mod.testFlag(Qt::ControlModifier);
  int key = e->key();
  if (key==Qt::Key_Home && (ctrl==false)) {
    if (shift==false)
      home();
    else
      homeshift();
  } else
    Bedit::keyPressEvent(e);
}

// ---------------------------------------------------------------------
Nedit::~Nedit()
{
  delete file;
}
