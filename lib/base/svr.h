#ifndef SVR_H
#define SVR_H

#include <QObject>
#include <QString>
#include <QStringList>
#include <list>
#include <stdint.h>

class Jcon : public QObject

{
  Q_OBJECT

public:
  Jcon() {};
  void cmd(std::string s);
  void cmddo(std::string s, bool line=false);
  void cmddop(std::string s);
  QString cmdr(std::string s);
  void immex(std::string s);
  void runimmx0(std::string s);
  void runimmx1(std::string s);

  int init(int argc, char* argv[], uintptr_t stackinit);
  void set(QString s,std::string t);

  std::list <std::string> Sentence;
  std::list <std::string> Later; // run after a definition is entered

public slots:
  void cmdSentences();

private:
  void cmddos();
  void cmdSentence(std::string s);
  void putSentence(std::string s, bool line);

};

bool svr_init(int argc, char* argv[], uintptr_t stackinit);
extern Jcon *jcon;
extern bool jecallback;
extern std::string wdQuery;

#endif
