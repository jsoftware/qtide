#ifndef HIGHJ_H
#define HIGHJ_H

#include <QSyntaxHighlighter>
#include <QTextEdit>
#include "../base/base.h"
#include "../base/style.h"

class Highj : public QSyntaxHighlighter
{

  Q_OBJECT

public:
  Highj(QTextDocument *parent=0);
  void init();
  void init1(QTextCharFormat *f,Style s);

protected:
  void highlightBlock(const QString &text);

private:
  void highlightBasicTokens(const QString &text);
  void highlightNB(const QString &text);

  struct HighlightingRule {
    QRegExp pattern;
    QTextCharFormat format;
  };
  QVector<HighlightingRule> highlightingRules;

  QTextCharFormat controlFormat;
  QTextCharFormat numberFormat;
  QTextCharFormat nounFormat;
  QTextCharFormat verbFormat;
  QTextCharFormat adverbFormat;
  QTextCharFormat conjunctionFormat;
  QTextCharFormat noundefFormat;
  QTextCharFormat singleLineCommentFormat;
  QTextCharFormat multiLineCommentFormat;
  QTextCharFormat stringFormat;
  QTextCharFormat functionFormat;
};

// the word at the cursor and its partner, e.g. ( and ) or if. and end.
QList<QTextEdit::ExtraSelection> highpair(const QTextCursor &c);

// term: highlights only the lines marked as J code, i.e. not the output
class HighTerm : public Highj
{

public:
  HighTerm(QTextDocument *parent=0) : Highj(parent) {}
  static const int CodeLine=QTextFormat::UserProperty;

protected:
  void highlightBlock(const QString &text);
};

#endif
