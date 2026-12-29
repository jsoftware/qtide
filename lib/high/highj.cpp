
/*
 * Note this contains experimental highlighting for J.
 * Current implementation attempts to suppport:
 * std::strings, numbers, primitive nouns, control words,
 * comments, multiline Note.
 * There is currently no context aware support (for example to show that control
 * words are not valid outside an explicit definition).
 */

#include <QRegularExpression>
#include <QTextBlock>

#include "../base/state.h"
#include "../high/high.h"

// ---------------------------------------------------------------------
Highj::Highj(QTextDocument *parent) : QSyntaxHighlighter(parent)
{
  init();
  HighlightingRule rule;

  QStringList controlPatterns;

  controlPatterns
      << "\\bassert\\." << "\\bbreak\\." << "\\bcontinue\\."
      << "\\breturn\\." << "\\bdo\\." << "\\bif\\."
      << "\\belse\\." << "\\belseif\\." << "\\bend\\."
      << "\\bfor\\." << "\\bselect\\." << "\\bcase\\."
      << "\\bfcase\\." << "\\bthrow\\." << "\\btry\\."
      << "\\bcatch\\." << "\\bcatchd\\." << "\\bcatcht\\."
      << "\\bwhile\\." << "\\bwhilst\\." << "\\bfor_[a-zA-Z][a-zA-Z0-9_]*\\."
      << "\\bgoto_[a-zA-Z][a-zA-Z0-9_]*\\." << "\\blabel_[a-zA-Z][a-zA-Z0-9_]*\\."
      ;

  foreach (const QString &pattern, controlPatterns) {
    rule.pattern = QRegExp(pattern);
    rule.format = controlFormat;
    highlightingRules.append(rule);
  }

  rule.pattern = QRegExp("\\b[_0-9][_0-9\\.a-zA-Z]*\\b");
  rule.format = numberFormat;
  highlightingRules.append(rule);

  rule.pattern = QRegExp("(_\\.|\\ba\\.|\\ba:)(?![\\.\\:])");
  rule.format = nounFormat;
  highlightingRules.append(rule);

  rule.pattern = QRegExp("((_?[0-9]:)|(__:)|(\\bp\\.\\.)|(\\b[AcCeEiIjLoprTuv]\\.)|(\\b[ipqsuxZ]:)|(\\{::)|([\\<\\>\\+\\*\\-\\%\\^\\$\\~\\|\\,\\#\\{\\}\\\"\\;\\?]\\.)|([\\<\\>\\_\\+\\*\\-\\%\\$\\~\\|\\,\\;\\#\\/\\\\[\\{\\}\\\"]:)|([\\<\\>\\=\\+\\*\\-\\%\\^\\$\\|\\,\\;\\#\\!\\[\\]\\{\\?]))(?![\\.\\:])");

  /* The line continuations below seem to break the RegExp so it doesn't work.
  rule.pattern = QRegExp("((_?[0-9]:)|             \
                          (\\bp\\.\\.)|            \
                          (\\b[AcCeEiIjLopr]\\.)|  \
                          (\\b[ipqsux]:)|          \
                          (\\{::)|                 \
                          ([\\<\\>\\+\\*\\-\\%\\^\\$\\~\\|\\,\\#\\{\\}\\\"\\;\\?]\\.)|   \
                          ([\\<\\>\\_\\+\\*\\-\\%\\$\\~\\|\\,\\;\\#\\/\\\\[\\{\\}\\\"]:)| \
                          ([\\<\\>\\=\\+\\*\\-\\%\\^\\$\\|\\,\\;\\#\\!\\[\\]\\{\\?]))    \
                          (?![\\.\\:])");
  */

  /*  The original gtk regular expressions for verbs.
        ((_?[0-9]:)|
        (\\bp\\.\\.)|
        (\\b[AcCeEiIjLopr]\\.)|
        (\\b[ipqsux]:)|
        ({::)|
        ([&lt;&gt;\+\*\-\%\^\$\~\|\,\#\{\}&quot;\?]\.)|
        ([&lt;&gt;\_\+\*\-\%\$\~\|\,\;\#\/\\\[\{\}&quot;]:)|
        ([&lt;&gt;\=\+\*\-\%\^\$\|\,\;\#\!\[\]\{\?]))
        (?![\.\:])
  */
  rule.format = verbFormat;
  highlightingRules.append(rule);

  rule.pattern = QRegExp("(([\\/\\\\]\\.)|(\\/\\.\\.)|(\\$::)|(\\]:)|(\\b[bfM]\\.)|([\\~\\/\\\\}]))(?![\\.\\:])");

  /* The line continuations below seem to break the RegExp so it doesn't work.
  rule.pattern = QRegExp("(([\\/\\]\\.)|    \
                           (\\b[bfMt]\\.)|  \
                           (\\bt:)|         \
                           ([\\~\\/\\\\}])) \
                          (?![\\.\\:])");
  */
  /* The original gtk regular expressions for adverbs.
        (([\/\\]\.)|
        (\%[[bfMt]\.)|
        (\%[t:)|
        ([\~\/\\\}]))
        (?![\.\:])

  */
  rule.format = adverbFormat;
  highlightingRules.append(rule);

  rule.pattern = QRegExp("((\\b[dDHmt]\\.)|(\\b[DfLS]:)|(\\bF(\\.\\.|\\.:|:\\.|::|\\.|:))|([\\[\\]]\\.)|(\\&\\.:)|([\\;\\!\\@\\&]\\.)|([\\^\\!\\`\\@\\&]:)|([\\\"\\`\\@\\&])|((^|\\s)[\\.\\:][\\.\\:])|((^|\\s)[\\.\\:]))(?![\\.\\:])");

  /* The line continuations below seem to break the RegExp so it doesn't work.
  rule.pattern = QRegExp("((\\b[dDHT]\\.)|
                           (\\b[DLS]:)|
                           (\\&\\.:)|
                           ([\\;\\!\\@\\&]\\.)|
                           ([\\^\\!\\`\\@\\&]:)|
                           ([\\\"\\`\\@\\&])|
                           (\\s[\\.\\:][\\.\\:])|
                           (\\s[\\.\\:]))
                          (?![\\.\\:])");
  */

  /*  The original gtk regular expressions for conjunctions.
        ((\%[[dDHT]\.)|
        (\%[[DLS]:)|
        (&amp;\.:)|
        ([\;\!\@&amp;]\.)|
        ([\^\!\`\@&amp;]:)|
        ([\"\`\@&amp;])|
        (\s[\.\:][\.\:])|
        (\s[\.\:]))
        (?![\.\:])
  */
  rule.format = conjunctionFormat;
  highlightingRules.append(rule);

  rule.pattern = QRegExp("\\{\\{(\\)[a-z*])?");
  rule.format = controlFormat;
  highlightingRules.append(rule);

  rule.pattern = QRegExp("\\}\\}");
  rule.format = controlFormat;
  highlightingRules.append(rule);

  rule.pattern = QRegExp("'[^']*'");
  rule.format = stringFormat;
  highlightingRules.append(rule);
}

void Highj::highlightBasicTokens(const QString &text)
{
  foreach (const HighlightingRule &rule, highlightingRules) {
    QRegExp expression(rule.pattern);
    int index = expression.indexIn(text);
    while (index >= 0) {
      int length = expression.matchedLength();
      setFormat(index, length, rule.format);
      index = expression.indexIn(text, index + length);
    }
  }
}

void Highj::highlightNB(const QString &text)
{
// NB. starts a comment only if there is an even number of ' before it,
// otherwise it is inside a string e.g. 'NB.'
  QRegExp comment("^[^']*('[^']*'[^']*)*\\bNB\\.");
  comment.setMinimal(true); // the first NB. in the line
  if (comment.indexIn(text)<0) return;
  int pos=comment.matchedLength()-3;
  setFormat(pos,text.size()-pos,singleLineCommentFormat);
}

// block states: the line ends within the text of a noun
enum {Code, Noundef, Nountext}; // 0 : 0 and {{)n

// words that belong together: ( ) are of kind Paren, if. end. of kind Control
// and {{ }} of kind Direct. The closing word has a negative kind
enum {Paren=1, Control, Direct, Noun}; // Noun is 0 : 0
struct Jword {
  int kind, pos, len;
};

// the words above in a line of code, but not those in strings and comments
static QList<Jword> jwords(const QTextBlock &b)
{
  static const QRegularExpression word(
    "'[^']*'?|\\bNB\\..*|[()]|"
    "\\b(?:if|for(?:_\\w+)?|while|whilst|select|try|end)\\.(?![.:])|"
    "\\{\\{(?:\\)[a-z*])?(?![.:])|\\}\\}(?![.:])|"
    "\\b(?:0\\s+:\\s*0|noun\\s+define)\\b");

  QList<Jword> r;
  QTextBlockFormat f=b.blockFormat();
  if (f.hasProperty(HighTerm::CodeLine) && !f.boolProperty(HighTerm::CodeLine)) return r;

  QString s=b.text();
  int state=b.previous().userState();
  int p=0;
  if (state==Noundef) return r;
  if (state==Nountext) {
    if (!s.startsWith("}}")) return r;
    r.append({-Direct,0,2});
    p=2;
  }

  QRegularExpressionMatchIterator it=word.globalMatch(s,p);
  while (it.hasNext()) {
    QRegularExpressionMatch m=it.next();
    int pos=m.capturedStart();
    QString t=m.captured();
    if (t[0]=='\'' || t.startsWith("NB.")) continue;
    int kind=Control;
    if (t=="(") kind=Paren;
    else if (t==")") kind=-Paren;
    else if (t=="end.") kind=-Control;
    else if (t[0]=='{') kind=Direct;
    else if (t[0]=='}') kind=-Direct;
    else if (t[0]=='0' || t.startsWith("noun")) kind=Noun;
    r.append({kind,pos,(int)t.size()});
    if (t=="{{)n") {
      p=s.indexOf("}}",m.capturedEnd());
      if (p<0) break;
      r.append({-Direct,p,2});
      it=word.globalMatch(s,p+2);
    }
  }
  return r;
}

// ---------------------------------------------------------------------
void Highj::highlightBlock(const QString &text)
{
  int n=text.size();
  setCurrentBlockState(Code);

  if (previousBlockState()==Noundef) {
    setFormat(0,n,noundefFormat);
    if (text.trimmed()!=")") setCurrentBlockState(Noundef);
    return;
  }

  QList<Jword> w=jwords(currentBlock());
  if (previousBlockState()==Nountext && w.isEmpty()) {
    setFormat(0,n,noundefFormat);
    setCurrentBlockState(Nountext);
    return;
  }

  // nouns are blank in s, so that their text is not taken as code
  QString s=text;
  for (int i=0; i<w.size(); i++) {
    int pos=w[i].pos;
    int len=w[i].len;
    if (w[i].kind==Noun)
      setCurrentBlockState(Noundef);
    else if (text.mid(pos,4)=="{{)n") {
      bool last=i+1==w.size();
      pos+=4;
      len=(last ? n : w[i+1].pos)-pos;
      if (last) setCurrentBlockState(Nountext);
    } else
      continue;
    setFormat(pos,len,noundefFormat);
    s.replace(pos,len,QString(len,' '));
  }
  highlightBasicTokens(s);
  highlightNB(s);
}

// find the partner of word n in line b, and set b and n to it
static bool findpair(QTextBlock &b, int &n)
{
  QList<Jword> w=jwords(b);
  int kind=qAbs(w[n].kind);
  int step=w[n].kind>0 ? 1 : -1;
  int same=0; // open words of the same kind
  int direct=0; // open {{ }}, their content is skipped

  for (;;) {
    n+=step;
    if (n<0 || n>=w.size()) {
      if (kind==Paren && !direct) return false; // a sentence is on one line
      b=step>0 ? b.next() : b.previous();
      if (!b.isValid()) return false;
      w=jwords(b);
      if (w.size()==1 && b.text().trimmed()==")") return false; // end of a definition
      n=step>0 ? -1 : w.size();
      continue;
    }
    int k=w[n].kind*step;
    if (qAbs(k)==kind && !direct) {
      if (k>0) same++;
      else if (same--==0) return true;
    } else if (qAbs(k)==Direct) {
      if (k>0) direct++;
      else if (direct--==0) return false;
    }
  }
}

QList<QTextEdit::ExtraSelection> highpair(const QTextCursor &c)
{
  QList<QTextEdit::ExtraSelection> r;
  QTextEdit::ExtraSelection s;
  QTextBlock b=c.block();
  int p=c.position()-b.position();
  QList<Jword> w=jwords(b);

  // a word that ends at the cursor comes before one that starts there
  int n=0;
  while (n<w.size() && (w[n].kind==Noun || p>w[n].pos+w[n].len)) n++;
  if (c.hasSelection() || n==w.size() || p<w[n].pos || b.text().trimmed()==")") return r;

  s.cursor=c;
  for (int i=0; i<2; i++) {
    int pos=b.position()+w[n].pos;
    s.cursor.setPosition(pos);
    s.cursor.setPosition(pos+w[n].len,QTextCursor::KeepAnchor);
    r.append(s);
    if (i==0 && !findpair(b,n)) break;
    w=jwords(b);
  }

  for (int i=0; i<r.size(); i++) {
    QTextCharFormat &f=r[i].format;
    f.setBackground(r.size()==2 ? config.BracketBack.color : config.BracketMiss.color);
    if (!config.BracketDefaultFore) {
      f.setForeground(config.BracketFore.color);
      f.setFontWeight(config.BracketFore.weight);
      f.setFontItalic(config.BracketFore.italic);
    }
  }
  return r;
}

void HighTerm::highlightBlock(const QString &text)
{
  if (currentBlock().blockFormat().boolProperty(CodeLine))
    Highj::highlightBlock(text);
  else
    setCurrentBlockState(0);
}

// ---------------------------------------------------------------------
// set up styles
void Highj::init()
{
  init1(&adverbFormat, config.adverbStyle);
  init1(&singleLineCommentFormat, config.commentStyle);
  init1(&multiLineCommentFormat, config.commentStyle);
  init1(&conjunctionFormat, config.conjunctionStyle);
  init1(&controlFormat, config.controlStyle);
  init1(&functionFormat, config.functionStyle);
  init1(&nounFormat, config.nounStyle);
  init1(&noundefFormat, config.noundefStyle);
  init1(&numberFormat, config.numberStyle);
  init1(&stringFormat, config.stringStyle);
  init1(&verbFormat, config.verbStyle);
}

// ---------------------------------------------------------------------
void Highj::init1(QTextCharFormat *f, Style s)
{
  f->setForeground(s.color);
  f->setFontItalic(s.italic);
  f->setFontWeight(s.weight);
}
