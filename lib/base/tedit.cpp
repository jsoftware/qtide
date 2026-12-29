/* J tedit */

#include <QApplication>
#include <QKeyEvent>
#include <QMenu>
#include <QMimeData>
#include <QScrollBar>
#include <QTextBlock>
#include <QTimer>

#include "base.h"
#include "tedit.h"

#include "dlog.h"
#include "state.h"
#include "term.h"
#include "svr.h"
#include "../high/high.h"

// using namespace std;
extern bool runcmd;
extern bool runsentences;
extern bool runshow;
extern int runterm;

// ---------------------------------------------------------------------
static QSyntaxHighlighter *highlightterm(QTextDocument *d)
{
  return new HighTerm(d);
}

// ---------------------------------------------------------------------
Tedit::Tedit()
{
  smprompt="";
  hasinput=false;
  inputpos=stashpos=0;
  inputbgn=QTextCursor(document());
  inputbgn.setKeepPositionOnInsert(true);
  highbgn=inputbgn;
  highlighter=highlightterm;
  type=0;
  ifResized=Tw=Th=0;
#ifdef Q_OS_ANDROID
  backButtonPressed=0;
#endif
  hScroll=horizontalScrollBar();
  ensureCursorVisible();
  setLineWrapMode(TextEdit::NoWrap);
  // Set margins to solve annoying scroll bar behaviour in last line (macOS).
  auto format = document()->rootFrame()->frameFormat();
  format.setBottomMargin(10);
  format.setTopMargin(2);
  format.setLeftMargin(2);
  format.setRightMargin(2);
  document()->rootFrame()->setFrameFormat(format);
  connect(this, SIGNAL(cursorPositionChanged()), this, SLOT(inputsync()));
  connect(this, SIGNAL(selectionChanged()), this, SLOT(inputsync()));
  connect(this, SIGNAL(textChanged()), this, SLOT(highlightCurrentLine()));
  connect(&config, SIGNAL(stylechanged()), this, SLOT(setstyle()));
}

// ---------------------------------------------------------------------
// append at end of text
// (note appendPlainText appends to new line)
void Tedit::append(QString s, bool code)
{
  if (runcmd)
    append_smoutput(s,code);
  else {
    inputkeep();
    appendtext(s,code);
    inputclose();
  }
  runcmd=false;
}

// ---------------------------------------------------------------------
// append smoutput if called from jedo
void Tedit::append_smoutput(QString s, bool code)
{
  inputkeep();
  removeprompt();
  if (s.size()) appendtext(s,code);
  appendtext(getprompt(),true);
  inputopen();
  inputrestore();
}

// ---------------------------------------------------------------------
void Tedit::appendHtml(const QString &s)
{
  bool b=hasinput;
  inputkeep();
  if (b) removeprompt();
  moveCursor(QTextCursor::End);
  blockfmt.setProperty(HighTerm::CodeLine,false);
  TextEdit::appendHtml(s);
  outputset();
  inputclose();
  if (b) append_smoutput("");
}

// ---------------------------------------------------------------------
// append with the mark for the highlighter
void Tedit::appendtext(QString s, bool code)
{
  blockfmt.setProperty(HighTerm::CodeLine,code);
  appendPlainText(s);
  if (!code) outputset();
}

#ifdef Q_OS_ANDROID
// ---------------------------------------------------------------------
void Tedit::backButtonTimer()
{
  backButtonPressed=0;
}
#endif

// ---------------------------------------------------------------------
void Tedit::docmd(QString t)
{
#ifdef DEBUG_JDO
  qDebug() << "tedit docmd " + t;
#endif
  runshow=false;
  runterm=1;
  t=uptoLF(t);
  dlog_add(t,readingdef());
  jcon->cmddo(q2s(t),true);
}

// ---------------------------------------------------------------------
void Tedit::docmddo(QString t)
{
#ifdef DEBUG_JDO
  qDebug() << "tedit docmddo " + t;
#endif
  t=uptoLF(t);
  runshow=false;
  runterm=0;
  jcon->cmddo(q2s(t));
}

// ---------------------------------------------------------------------
void Tedit::docmdp(QString t,bool show,bool same)
{
#ifdef DEBUG_JDO
  qDebug() << "tedit docmdp " + t;
#endif
  t=uptoLF(t);
  bool cmt="NB."==dlb(t).left(3);
  runshow=same && t.trimmed().size()>0 && !cmt && !readingdef();
  if (show) inputshow(t);
  if (runshow) {
    dlog_add(t);
    jcon->cmddo("output_jrx_=:i.0 0");
    jcon->cmddo("output_jrx_=:"+q2s(t));
    runterm=jecallback ? 3 : 1;
    jcon->cmddo("output_jrx_");
  } else
    docmd(t);
}

// ---------------------------------------------------------------------
void Tedit::docmds(QString s,bool show,bool same,bool term)
{
#ifdef DEBUG_JDO
  qDebug() << "tedit docmds " + s;
#endif
  runshow=same;
  runterm=(show || term) ? 1 : 0;
  std::string f=show ? "0!:101" : "0!:100";
  jcon->set("inputx_jrx_",q2s(s));
#if defined(Q_OS_ANDROID) || defined(Q_OS_WASM)
  jcon->cmddo(f + " inputx_jrx_");
#else
  jcon->immex(f + " inputx_jrx_");
#endif
}

// ---------------------------------------------------------------------
void Tedit::docmdx(QString t)
{
  t=uptoLF(t);
  runterm=1;
  inputshow(t);
  docmd(t);
}

// ---------------------------------------------------------------------
void Tedit::enter()
{
  QTextCursor c = textCursor();
  if (c.blockNumber()>=inputbgn.blockNumber())
    inputenter();
  else {
    // copy an earlier line to the input
    QString s=c.block().text();
    QString t=codetext(s);
    inputset(t);
    if (config.KeepCursorPosOnRecall)
      setcurpos(inputbgn.position()+qMax(0,getpositioninblock(c)-s.size()+t.size()));
  }

  // Scroll to very bottom to prevent scroll bar covering last line (macOS).
  verticalScrollBar()->setValue(verticalScrollBar()->maximum());
}

// ---------------------------------------------------------------------
// the prompt to show: text from sm prompt, if any, or the prompt of J
QString Tedit::getprompt()
{
  if (!jecallback) prompt="   ";
  QString s=smprompt.size() ? smprompt : prompt;
  smprompt="";
  return s;
}

// ---------------------------------------------------------------------
// highlight all lines of the sentence being entered, e.g. of a definition or
// of pasted text. In earlier text, only the line of the cursor
void Tedit::highlightCurrentLine()
{
  int p=highbgn.block().position();
  if (readcurpos()>=p)
    highlightLines(p,document()->lastBlock().position());
  else
    TextEdit::highlightCurrentLine();
  if (config.TermSyntaxHighlight)
    setExtraSelections(extraSelections()+highpair(textCursor()));
}

// ---------------------------------------------------------------------
// insert at end of text
// (note appendPlainText appends to new line)
void Tedit::insert(QString s)
{
  moveCursor(QTextCursor::End);
  insertPlainText(s);
}

// ---------------------------------------------------------------------
void Tedit::itemActivated(QListWidgetItem *item)
{
  term->activateWindow();
  term->raise();
  recallset(item->data(Qt::UserRole).toString(),true);
}

// ---------------------------------------------------------------------
void Tedit::keyPressEvent(QKeyEvent *e)
{
  if (shellkey(e)) return;
  Qt::KeyboardModifiers mod = app->keyboardModifiers();
  bool shift = mod.testFlag(Qt::ShiftModifier);
  bool ctrl = mod.testFlag(Qt::ControlModifier);
  int key = e->key();

  if (ctrl>shift) {
    switch (key) {
    case Qt::Key_D :
      new Slog();
      break;
    case Qt::Key_Return:
      enter();
      break;
    default:
      TextEdit::keyPressEvent(e);
    }
    return;
  }

  if (shift>ctrl) {
    switch (key) {
    case Qt::Key_Home:
      homeshift();
      break;
    default:
      TextEdit::keyPressEvent(e);
    }
    return;
  }

  if (shift) {
    TextEdit::keyPressEvent(e);
    return;
  }

  switch (key) {
  case Qt::Key_Home:
    home();
    break;
    return;
  case Qt::Key_Return:
  case Qt::Key_Enter:
    enter();
    break;
  case Qt::Key_Escape:
    e->ignore();
    break;

  default:
    TextEdit::keyPressEvent(e);
  }
}

// ---------------------------------------------------------------------
void Tedit::keyReleaseEvent(QKeyEvent *event)
{
// separate ANDROID code avoids compiler warnings
#ifdef Q_OS_ANDROID
  switch (event->key()) {
  case Qt::Key_Back:
    if (2>backButtonPressed) {
      if (0==backButtonPressed) QTimer::singleShot(2000, this, SLOT(backButtonTimer()));
      backButtonPressed++;
    } else {
      if (!term->filequit(true))
        event->accept();
    }
    break;
  default:
    TextEdit::keyReleaseEvent(event);
  }
#else
  TextEdit::keyReleaseEvent(event);
#endif
}

void Tedit::load(QString s, bool d)
{
  docmdx((loadcmd(s,d)));
}

// ---------------------------------------------------------------------
QString Tedit::loadcmd(QString s, bool d)
{
  QString r = d ? "loadd " : "load ";
  return r + quote(s);
}

// ---------------------------------------------------------------------
void Tedit::loadscript(QString s,bool show)
{
  tedit->docmdp(loadcmd(s,false),show, false);
}

// ---------------------------------------------------------------------
// the text now ends with output
void Tedit::outputset()
{
  highbgn.movePosition(QTextCursor::End);
  highlightCurrentLine();
}

// ---------------------------------------------------------------------
// remove the last line if it is a blank prompt. In a definition it is empty,
// and select BlockUnderCursor would not work
void Tedit::removeprompt()
{
  moveCursor(QTextCursor::End);
  QTextCursor c = textCursor();
  QString t = c.block().text();
  if (t.trimmed().size() || (t.isEmpty() && !hasinput)) return;
  c.movePosition(QTextCursor::StartOfBlock,QTextCursor::KeepAnchor);
  c.movePosition(QTextCursor::Left,QTextCursor::KeepAnchor);
  c.removeSelectedText();
}

// ---------------------------------------------------------------------
// run all script
// implemented as loadd ...
void Tedit::runall(QString s, bool show)
{
  runshow=false;
  runterm=1;
  jcon->cmddo(q2s(loadcmd(s,show)));
}

// ---------------------------------------------------------------------
void Tedit::setprompt()
{
  append(getprompt(),true);
  inputopen();
  if (!readingdef()) dlog_close();
  hScroll->triggerAction(QScrollBar::SliderToMinimum);
  moveCursor(QTextCursor::End);
  inputrestore();
}

// ---------------------------------------------------------------------
void Tedit::showcmd(QString t)
{
  append_smoutput(getprompt()+t);
  runcmd=true;
}

// ---------------------------------------------------------------------
void Tedit::setstyle()
{
  setcolors(this,config.TermFore,config.TermBack,config.TermSelt,config.TermSelb);
  if (config.TermSyntaxHighlight)
    sethighlighter(highlighter,document());
  highlightCurrentLine();
}

// ---------------------------------------------------------------------
void Tedit::setresized(int s)
{
  this->ifResized = s;
}

// ---------------------------------------------------------------------
// if cursor and selection are in the input
bool Tedit::atinput()
{
  return textCursor().selectionStart()>=inputbgn.position();
}

// ---------------------------------------------------------------------
// clear the term, keeping the input
void Tedit::clear()
{
  inputkeep();
  TextEdit::clear();
  outputset();
  inputclose();
}

// ---------------------------------------------------------------------
// remove leading blanks, except in a definition
QString Tedit::codetext(QString s)
{
  return readingdef() ? s : dlb(s);
}

// ---------------------------------------------------------------------
// the standard menu has no Paste if the text there cannot be changed
void Tedit::contextMenuEvent(QContextMenuEvent *e)
{
  if (atinput()) {
    TextEdit::contextMenuEvent(e);
    return;
  }
  QMenu *m=createStandardContextMenu();
  m->addAction("&Paste",this,SLOT(paste()));
  m->setAttribute(Qt::WA_DeleteOnClose);
  m->popup(e->globalPos());
}

// ---------------------------------------------------------------------
// text can only be dropped on an editable widget
void Tedit::dragEnterEvent(QDragEnterEvent *e)
{
  inputback();
  TextEdit::dragEnterEvent(e);
}

// ---------------------------------------------------------------------
// copy, do not move
void Tedit::dropEvent(QDropEvent *e)
{
  e->setDropAction(Qt::CopyAction);
  TextEdit::dropEvent(e);
  e->setDropAction(Qt::CopyAction); // Qt has reset it
  inputback();                      // and moved the cursor without a signal
}

// ---------------------------------------------------------------------
// return cursor to where it was in the input, if it is not there
void Tedit::inputback()
{
  if (atinput()) return;
  int p=inputbgn.position();
  setcurpos(qBound(p,p+inputpos,document()->characterCount()-1));
}

// ---------------------------------------------------------------------
void Tedit::inputclose()
{
  hasinput=false;
  inputbgn.movePosition(QTextCursor::End);
  document()->clearUndoRedoStacks();
  inputsync();
}

// ---------------------------------------------------------------------
// enter the input. If there are several lines, e.g. from paste, then the
// others are entered in turn, each when J is ready for it (see inputopen)
void Tedit::inputenter()
{
  QStringList s=inputtext().split('\n');
  // if J has a line entered before, and has not yet given a prompt
  bool busy=!hasinput && (jecallback ? !jcon->Sentence.empty() : runsentences);
  if (pending.isEmpty() && !busy) {
    pending=s.mid(1);
    inputset("");
    docmdx(s.at(0));
    return;
  }
  // wait for the next prompt
  pending+=s;
  inputset("");
  if (busy)
    runterm=1; // a prompt is then given
  else if (!hasinput)
    setprompt();
}

// ---------------------------------------------------------------------
// remove the text of the input. It is shown again by inputrestore
void Tedit::inputkeep()
{
  QString s=inputtext();
  if (s.isEmpty()) return;
  stashpos=inputstash.size()+inputpos;
  inputstash+=s;
  inputset("");
}

// ---------------------------------------------------------------------
// keys in the input that could move to the prompt or delete it
bool Tedit::inputkey(QKeyEvent *e, Qt::KeyboardModifiers mod)
{
  int key=e->key();
  QTextCursor c=textCursor();
  int bgn=inputbgn.position();
  int block=c.block().position();
  int linebgn=qMax(bgn,block); // start of line, after any prompt
  QTextCursor w=c;
  w.movePosition(QTextCursor::PreviousWord);
  int wordbgn=qMax(bgn,w.position());
  bool home=key==Qt::Key_Home; // on a Mac, this is the start of document

  if (e->matches(QKeySequence::MoveToPreviousChar))
    return c.position()==bgn && !c.hasSelection();
  if (e->matches(QKeySequence::MoveToPreviousWord)) {
    setcurpos(wordbgn);
    return true;
  }
  if (e->matches(QKeySequence::MoveToStartOfLine) ||
      e->matches(QKeySequence::MoveToStartOfBlock) || (home && mod==Qt::NoModifier)) {
    setcurpos(linebgn);
    return true;
  }
  if (e->matches(QKeySequence::SelectStartOfLine) ||
      e->matches(QKeySequence::SelectStartOfBlock) || (home && mod==Qt::ShiftModifier)) {
    c.setPosition(linebgn,QTextCursor::KeepAnchor);
    setTextCursor(c);
    return true;
  }

  bool back=key==Qt::Key_Backspace || e->matches(QKeySequence::Backspace);
  bool all=e->matches(QKeySequence::DeleteCompleteLine);
  bool toline=false;
#ifdef __APPLE__
  all=key==Qt::Key_U && mod==Qt::MetaModifier;
  toline=back && mod==Qt::ControlModifier;
#endif
  if (all) {
    inputset("");
    return true;
  }
  if (back && !c.hasSelection()) {
    if (toline)
      c.setPosition(linebgn,QTextCursor::KeepAnchor);
    else if (e->matches(QKeySequence::DeleteStartOfWord))
      c.setPosition(wordbgn,QTextCursor::KeepAnchor);
    else
      return c.position()==bgn;
    c.removeSelectedText();
    return true;
  }

  // new line, indented as this one
  if ((key==Qt::Key_Return || key==Qt::Key_Enter) && mod==Qt::ShiftModifier) {
    int n=initialblanks(c.block().text().mid(linebgn-block));
    c.insertText("\n"+QString(qMin(n,c.position()-linebgn),' '));
    setTextCursor(c);
    return true;
  }
  return false;
}

// ---------------------------------------------------------------------
void Tedit::inputMethodEvent(QInputMethodEvent *e)
{
  if (e->commitString().size() || e->preeditString().size())
    inputback();
  TextEdit::inputMethodEvent(e);
}

// ---------------------------------------------------------------------
// the last line is now the input line. The prompt is its initial blanks,
// other text from sm prompt is input
void Tedit::inputopen()
{
  QTextBlock b=document()->lastBlock();
  hasinput=true;
  inputbgn.setPosition(b.position()+qMin(initialblanks(b.text()),initialblanks(prompt)));
  document()->clearUndoRedoStacks();
  // within a definition, start again only after output
  if (!readingdef() || !highbgn.blockFormat().boolProperty(HighTerm::CodeLine))
    highbgn.setPosition(b.position());
  highlightCurrentLine();
  inputsync();
  if (pending.size())
    QTimer::singleShot(0,this,SLOT(runpending()));
}

// ---------------------------------------------------------------------
void Tedit::inputrestore()
{
  // sm prompt may have given new input
  if (inputstash.isEmpty() || inputtext().size()) return;
  inputset(inputstash);
  inputstash="";
  setcurpos(inputbgn.position()+stashpos);
  document()->clearUndoRedoStacks();
}

// ---------------------------------------------------------------------
// replace the input
void Tedit::inputset(QString s)
{
  QTextCursor c(document());
  c.setPosition(inputbgn.position());
  c.movePosition(QTextCursor::End,QTextCursor::KeepAnchor);
  c.insertText(s);
  moveCursor(QTextCursor::End);
}

// ---------------------------------------------------------------------
// show s as an input line that is run
void Tedit::inputshow(QString s)
{
  inputkeep();
  if (!hasinput) {
    append(getprompt(),true);
    inputopen();
  }
  inputset(s);
  inputclose();
}

// ---------------------------------------------------------------------
// after a change to the cursor or selection
void Tedit::inputsync()
{
  Qt::TextInteractionFlags f=Qt::TextEditorInteraction;
  if (atinput())
    inputpos=readcurpos()-inputbgn.position();
  else
    f=Qt::TextSelectableByMouse|Qt::TextSelectableByKeyboard;
  if (f!=textInteractionFlags())
    setTextInteractionFlags(f);
}

// ---------------------------------------------------------------------
QString Tedit::inputtext()
{
  QTextCursor c(document());
  c.setPosition(inputbgn.position());
  c.movePosition(QTextCursor::End,QTextCursor::KeepAnchor);
  QString s=c.selectedText();
  s.replace(QChar(0x2029),'\n');
  s.replace(QChar(0x2028),'\n');
  return s;
}

// ---------------------------------------------------------------------
// used by paste, drop and paste of the X11 selection
void Tedit::insertFromMimeData(const QMimeData *d)
{
  QString s=d->text(); // d may change when the selection changes
  s.replace("\r\n","\n");
  s.replace('\r','\n');
  if (s.endsWith('\n')) s.chop(1); // Enter gives the last one
  if (s.isEmpty()) return;
  inputback();
  if (inputtext().isEmpty()) s=codetext(s);
  textCursor().insertText(s);
  ensureCursorVisible();
}

// ---------------------------------------------------------------------
// insert text from user keys at the cursor, or at the end of the line
void Tedit::inserttext(QString s, bool eol)
{
  inputback();
  if (eol) moveCursor(QTextCursor::EndOfBlock, QTextCursor::MoveAnchor);
  textCursor().insertText(s);
}

// ---------------------------------------------------------------------
// paste of the X11 selection needs an editable widget
void Tedit::mouseReleaseEvent(QMouseEvent *e)
{
  if (e->button()==Qt::MiddleButton) inputback();
  TextEdit::mouseReleaseEvent(e);
}

// ---------------------------------------------------------------------
// if J is reading the lines of an explicit definition, or calls for input with 1!:1. The prompt is then empty
bool Tedit::readingdef()
{
  return jecallback && prompt.isEmpty();
}

// ---------------------------------------------------------------------
// show previous or next entry from the input log
void Tedit::recall(int m)
{
  QString s=inputtext();
  if (dlog_recall(m,s,readingdef()))
    recallset(s,m<0);
  else
    inputback();
}

// ---------------------------------------------------------------------
// show s from the input log. For several lines, the cursor is put in the
// top or last line, so that Up and Down there go on through the log
void Tedit::recallset(QString s, bool top)
{
  inputset(s);
  int n=s.indexOf('\n');
  if (top && n>=0) setcurpos(inputbgn.position()+n);
}

// ---------------------------------------------------------------------
// enter the next of several lines. Text typed meanwhile is kept
void Tedit::runpending()
{
  if (pending.size() && hasinput)
    docmdx(codetext(pending.takeFirst()));
}

// ---------------------------------------------------------------------
void Tedit::setPlainText(const QString &s)
{
  bool b=hasinput;
  inputkeep();
  TextEdit::setPlainText(s);
  outputset();
  inputclose();
  if (b) {
    inputopen();
    inputrestore();
  }
}

// ---------------------------------------------------------------------
// handle keys that differ from the default, return if done
bool Tedit::shellkey(QKeyEvent *e)
{
  int key=e->key();
  Qt::KeyboardModifiers mod=e->modifiers() & ~(Qt::KeypadModifier|Qt::GroupSwitchModifier);
  bool ctrlshift=mod==(Qt::ControlModifier|Qt::ShiftModifier);
  bool in=atinput();
  int row=textCursor().blockNumber();

  if (key==Qt::Key_Escape && pending.size()) {
    pending.clear();
    return true;
  }

  // history, or move in an input of several lines
  if (e->matches(QKeySequence::MoveToPreviousLine) || (ctrlshift && key==Qt::Key_Up)) {
    if (in && row>inputbgn.blockNumber() && !ctrlshift) return false;
    recall(-1);
    return true;
  }
  if (e->matches(QKeySequence::MoveToNextLine) || (ctrlshift && key==Qt::Key_Down)) {
    if (in && row<document()->blockCount()-1 && !ctrlshift) return false;
    recall(1);
    return true;
  }
  if (in) return inputkey(e,mod);

  // in earlier text, keys that would change it go back to the input
  bool del=key==Qt::Key_Backspace || key==Qt::Key_Delete || e->matches(QKeySequence::Backspace);
  QString t=e->text();
  if (del || e->matches(QKeySequence::Paste) ||
      (t.size() && (t.at(0).isPrint() || t.at(0)=='\t') &&
       mod!=Qt::ControlModifier && !ctrlshift))
    inputback();
  return del;
}
