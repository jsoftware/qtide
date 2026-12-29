
#include <QVBoxLayout>

#include "base.h"
#include "dlog.h"
#include "recent.h"
#include "state.h"
#include "tedit.h"
#include "term.h"

// using namespace std;

QFile *InputLogFile;

int InputLogMax;
QStringList InputLog;

// An entry has all lines of an explicit definition, separated by LF. In the
// file, LF there is written as LogLF.
static const QChar LogLF(0x1f);
static bool InputLogOpen=false; // if J has not finished the last entry
static int InputLogUp=0;        // steps up from the end of the log
static QString InputDraft;      // input line at the end of the log

void dlog_max();
QStringList makeitems();
QStringList qsremdups(const QStringList list);
QStringList qsreverse(const QStringList list);

bool ischaracter(int);

// ---------------------------------------------------------------------
Slog::Slog()
{
  setAttribute(Qt::WA_DeleteOnClose);
  Filter="";
  LogList.append(makeitems());
  setWindowTitle("Input Log");
  QList<int>d=config.winpos_read("Dlog");
#ifdef SMALL_SCREEN
  move(0,0);
  resize(term->width(),term->height());
#else
  resize(qMax(300,d[2]),qMax(300,d[3]));
#endif
  s = new SlogList(this);
#ifdef Q_OS_ANDROID
  connect(s, SIGNAL(itemClicked(QListWidgetItem*)),
          this,SLOT(itemActivated()));
  connect(s, SIGNAL(itemClicked(QListWidgetItem*)),
          tedit,SLOT(itemActivated(QListWidgetItem*)));
#else
  connect(s, SIGNAL(itemActivated(QListWidgetItem*)),
          this,SLOT(itemActivated()));
  connect(s, SIGNAL(itemActivated(QListWidgetItem*)),
          tedit,SLOT(itemActivated(QListWidgetItem*)));
#endif
  t=new QLabel();
  t->hide();
  QVBoxLayout *b = new QVBoxLayout;
  b->setContentsMargins(0,0,0,0);
  b->setSpacing(0);
  b->addWidget(s);
  b->addWidget(t);
  setLayout(b);
  showlist();
#ifndef NMDIALOG
  exec();
#else
  show();
#endif
}

// ---------------------------------------------------------------------
void Slog::addfilter(QString s)
{
  Filter+=s;
  bool b=hasuppercase(Filter);
  LogList.append(LogList.last().filter(Filter,b ? Qt::CaseSensitive : Qt::CaseInsensitive));
  t->show();
  showlist();
}

// ---------------------------------------------------------------------
void Slog::delfilter(bool all)
{
  if (Filter.isEmpty()) return;
  if (all) {
    Filter="";
    LogList=LogList.mid(0,1);
  } else {
    Filter.remove(Filter.size()-1,1);
    LogList.removeLast();
  }
  showlist();
}

// ---------------------------------------------------------------------
bool Slog::hasuppercase(QString s)
{
  QString t=s.toUpper();
  for (int i=0; i<s.size(); i++)
    if (s[i]==t[i]) return true;
  return false;
}

// ---------------------------------------------------------------------
void Slog::itemActivated()
{
  savepos();
  close();
}

// ---------------------------------------------------------------------
void Slog::keyPressEvent(QKeyEvent *event)
{
  int k=event->key();
  if (ischaracter(k))
    addfilter(event->text());
  else
    QDialog::keyPressEvent(event);
}

// ---------------------------------------------------------------------
void Slog::reject()
{
  savepos();
  QDialog::reject();
}

// ---------------------------------------------------------------------
void Slog::savepos()
{
  config.winpos_save(this,"Dlog");
}

// ---------------------------------------------------------------------
void Slog::showlist()
{
  QStringList p=LogList.last();
  t->setText(" " + Filter);
  s->clear();
  foreach (QString e,p) {
    QString t=e.section('\n',0,0).left(250);
    if (t.size()<e.size()) t+=" ...";
    QListWidgetItem *w=new QListWidgetItem(t);
    w->setData(Qt::UserRole,e);
    s->addItem(w);
  }
  s->setCurrentRow(p.size()-1);
}

// ---------------------------------------------------------------------
SlogList::SlogList(Slog *p)
{
  pform=p;
}

// ---------------------------------------------------------------------
void SlogList::keyPressEvent(QKeyEvent *event)
{
  if (event->key()==Qt::Key_Backspace) {
    pform->delfilter(event->modifiers() & (Qt::ControlModifier | Qt::ShiftModifier));
    event->accept();
    return;
  }
  if (event->key()==Qt::Key_Escape || ischaracter(event->key()))
    event->ignore();
  else {
#ifdef __APPLE__
    if (event->key() == Qt::Key_Enter || event->key() == Qt::Key_Return) {
      emit itemActivated(currentItem());
      return event->accept();
    }
#endif
    QListWidget::keyPressEvent(event);
  }
}

// ---------------------------------------------------------------------
QStringList makeitems()
{
  QStringList items;
  QString s,t;
  QString p=tedit->getprompt();
  int len=p.size();
  for (int i=0; i<InputLog.size(); i++) {
    t = s = InputLog.value(i);
    t.truncate(len);
    if (p == t)
      s.remove(0,len);
    items.append(s);
  }
  return qsremdups(items);
}

// ---------------------------------------------------------------------
// more: if s is read by J as part of the last sentence, i.e. it is a line
// of an explicit definition
void dlog_add(QString s, bool more)
{
  InputLogUp=0;
  if (more && InputLogOpen) {
    InputLog.last()+='\n'+s;
    if (config.MaxInputLog>0) cfappend(InputLogFile,LogLF+s);
    return;
  }
  s=s.trimmed();
  if (s.size() == 0) return;
  InputLog.append(s);
  InputLogOpen=true;
  if (config.MaxInputLog>0) cfappend(InputLogFile,"\n"+s);
}

// ---------------------------------------------------------------------
// J has finished the last sentence
void dlog_close()
{
  InputLogOpen=false;
  InputLog=qsremdups(InputLog);
  dlog_max();
}

// ---------------------------------------------------------------------
QString dlog_get(void)
{
  return InputLog.join("\n");
}

// ---------------------------------------------------------------------
void dlog_init()
{
  InputLogMax = qMax(config.MaxInputLog,100);
  if (config.MaxInputLog==0) return;
  InputLogFile = new QFile(config.ConfigPath.filePath("inputlog.dat"));
  QString s = cfread(InputLogFile);
  s.remove('\r');
  QStringList t = s.split("\n",_SkipEmptyParts);
  t.replaceInStrings(LogLF,"\n");
  t = qsreverse(t);
  t.removeDuplicates();
  InputLog = qsreverse(t);
  dlog_max();
  dlog_write();
}

// ---------------------------------------------------------------------
void dlog_max()
{
  int p = InputLog.size() - InputLogMax;
  if (p > 0)
    for (int i=0; i<p; i++)
      InputLog.removeFirst();
}

// ---------------------------------------------------------------------
// move through the log as a shell does
// s is the text of the input line. The text entered so far is kept
// when moving up from the end of the log, and is given back on return
// more: as in dlog_add. The lines of the definition are then given singly
bool dlog_recall(int m, QString &s, bool more)
{
  QStringList p=InputLog;
  if (more && InputLogOpen)
    p=p.mid(0,p.size()-1)+p.last().split('\n');
  int len=p.size();
  int up=qBound(0,InputLogUp-m,len);
  if (up==InputLogUp) return false;
  if (InputLogUp==0) InputDraft=s;
  InputLogUp=up;
  s=(up==0) ? InputDraft : p.at(len-up);
  return true;
}

// ---------------------------------------------------------------------
void dlog_set(QString s)
{
  InputLog=s.split('\n',_SkipEmptyParts);
  dlog_close();
  dlog_write();
}

// ---------------------------------------------------------------------
// write and clean up when session closes
void dlog_write()
{
  if (config.MaxInputLog>0)
    cfwrite(InputLogFile,qsremdups(InputLog).replaceInStrings("\n",LogLF).join("\n"));
}

// ---------------------------------------------------------------------
bool ischaracter(int k)
{
  return ((30<=k) && k<=255);
}

// ---------------------------------------------------------------------
QStringList qsremdups(const QStringList list)
{
  QStringList s=qsreverse(list);
  s.removeDuplicates();
  return qsreverse(s);
}

// ---------------------------------------------------------------------
QStringList qsreverse(const QStringList list)
{
  QStringList r;
  for (int i=list.size()-1; i>=0; i--)
    r.append(list.at(i));
  return r;
}
