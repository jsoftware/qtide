#ifndef TEDIT_H
#define TEDIT_H

#include <QListWidgetItem>
#include "textedit.h"

class Tedit : public TextEdit
{
  Q_OBJECT

public:
  Tedit();

  void append(QString s, bool code=false);
  void append_smoutput(QString s, bool code=false);
  void appendHtml(const QString &);
  void clear();
  QString getprompt();
  void insert(QString s);
  void inputset(QString s);
  void inserttext(QString s, bool eol);
  void load(QString s, bool d);
  QString loadcmd(QString s, bool d);
  bool readingdef();
  void removeprompt();
  void setPlainText(const QString &);
  void setprompt();
  void setresized(int);
  void showcmd(QString t);

  QScrollBar *hScroll;
  int ifResized, Tw, Th;
  QString prompt;
  QString smprompt;

public slots:
  void docmddo(QString t);
  void docmdp(QString t, bool show, bool same);
  void docmds(QString t, bool show, bool same=false, bool term=false);
  void docmdx(QString t);
  void itemActivated(QListWidgetItem *);
  void loadscript(QString s,bool show);
  void runall(QString s, bool show=true);
  void setstyle();

protected:
  void contextMenuEvent(QContextMenuEvent *);
  void dragEnterEvent(QDragEnterEvent *);
  void dropEvent(QDropEvent *);
  void inputMethodEvent(QInputMethodEvent *);
  void insertFromMimeData(const QMimeData *);
  void mouseReleaseEvent(QMouseEvent *);

private slots:
  void inputsync();
  void runpending();
#ifdef Q_OS_ANDROID
  void backButtonTimer();
#endif

private:
  void docmd(QString t);
  void keyPressEvent(QKeyEvent *);
  void keyReleaseEvent(QKeyEvent *);
  void enter();
#ifdef Q_OS_ANDROID
  int backButtonPressed;
#endif
  void togglemode();

  void appendtext(QString s, bool code);
  void highlightCurrentLine();
  void outputset();

  // term as a shell, see tedit.cpp
  bool atinput();
  QString codetext(QString s);
  void inputback();
  void inputclose();
  void inputenter();
  void inputkeep();
  bool inputkey(QKeyEvent *, Qt::KeyboardModifiers);
  void inputopen();
  void inputrestore();
  void inputshow(QString s);
  QString inputtext();
  void recall(int m);
  void recallset(QString s, bool top);
  bool shellkey(QKeyEvent *);

  bool hasinput;        // if there is an input line with a prompt
  QTextCursor inputbgn; // start of the input
  int inputpos;         // last cursor position in the input
  QString inputstash;   // input to show again with the next prompt
  int stashpos;         // cursor position in inputstash
  QStringList pending;  // lines still to be entered
  QTextCursor highbgn;  // start of the highlighted lines
};

extern Tedit *tedit;

#endif
