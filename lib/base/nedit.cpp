#include <QApplication>
#include <QTextBlock>

#include "base.h"
#include "nedit.h"
#include "state.h"
#include "term.h"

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
  QPalette p = palette();
  p.setColor(QPalette::Base, config.EditBack.color);
  p.setColor(QPalette::Text, config.EditFore.color);
  p.setColor(QPalette::Highlight, config.EditSelb.color);
  p.setColor(QPalette::HighlightedText, config.EditSelt.color);
  setPalette(p);
  if(highlighter)highlighter(document());
  connect(this, &QPlainTextEdit::cursorPositionChanged,
          this, &Nedit::matchBrackets);
  connect(this, &QPlainTextEdit::textChanged,
          this, &Nedit::matchBrackets);
}

// ---------------------------------------------------------------------
void Nedit::matchBrackets()
{
  // Rebuild the current-line selection before adding the matching pair.
  highlightCurrentLine();
  QList<QTextEdit::ExtraSelection> selections = extraSelections();
  QTextCursor cursor = textCursor();
  QTextBlock block = cursor.block();
  if (!block.isValid() || cursor.hasSelection()) return;

  QString line = block.text();
  int pos = cursor.position() - block.position();
  QList<int> stack;
  QMap<int,int> pairs;
  bool quoted = false;

  for (int i=0; i<line.size(); ++i) {
    QChar ch = line.at(i);
    if (ch == '\'') {
      quoted = !quoted;
      continue;
    }
    if (quoted) continue;
    if (line.mid(i,3) == "NB." &&
        (i==0 || (!line.at(i-1).isLetterOrNumber() && line.at(i-1)!='_')))
      break;
    if (ch == '(') {
      stack.append(i);
    } else if (ch == ')' && !stack.isEmpty()) {
      int opening = stack.takeLast();
      pairs.insert(opening,i);
      pairs.insert(i,opening);
    }
  }

  int bracket = pairs.contains(pos-1) ? pos-1 : pos;
  if (!pairs.contains(bracket)) return;

  int positions[] = {bracket, pairs.value(bracket)};
  for (int i=0; i<2; ++i) {
    QTextEdit::ExtraSelection selection;
    selection.format.setBackground(config.BracketBack.color);
    if (config.BracketDefaultFore) {
      selection.format.setForeground(palette().color(QPalette::Text));
    } else {
      selection.format.setForeground(config.BracketFore.color);
      selection.format.setFontWeight(config.BracketFore.weight);
      selection.format.setFontItalic(config.BracketFore.italic);
    }
    selection.cursor = QTextCursor(document());
    selection.cursor.setPosition(block.position()+positions[i]);
    selection.cursor.movePosition(QTextCursor::Right,QTextCursor::KeepAnchor);
    selections.append(selection);
  }
  setExtraSelections(selections);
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
