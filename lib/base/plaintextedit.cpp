
#ifndef QT_NO_PRINTER
#ifdef QT50
#include <QtPrintSupport/QPrinter>
#else
#include <QPrinter>
#endif
#endif

#include <QPainter>
#include <QTextBlock>

#include "plaintextedit.h"
#include "dialog.h"
#include "state.h"

// ---------------------------------------------------------------------
PlainTextEdit::PlainTextEdit(QWidget *parent) : QPlainTextEdit(parent)
{
  acceptKeyBack=false;
}

// ---------------------------------------------------------------------
void PlainTextEdit::keyReleaseEvent(QKeyEvent *event)
{
#ifdef Q_OS_ANDROID
  if ((event->key()==Qt::Key_Back) && (!acceptKeyBack)) {
    QPlainTextEdit::keyReleaseEvent(event);
    event->ignore();
    return;
  } else QPlainTextEdit::keyReleaseEvent(event);
#else
  QPlainTextEdit::keyReleaseEvent(event);
  highlighter=0;
#endif
}

// ---------------------------------------------------------------------
// update without clearing undo/redo history
void PlainTextEdit::updatetext(QString s)
{
  QTextCursor c=textCursor();
  c.select (QTextCursor::Document);
  c.insertText(s);
  setTextCursor(c);
}

#ifndef QT_NO_PRINTER
// ---------------------------------------------------------------------
void PlainTextEdit::print(QPrinter * printer)
{
  QTextDocument *d = document()->clone();
  if(highlighter) highlighter(d);
  d->print(printer);
  delete d;
}

void PlainTextEdit::printPreview(QPrinter * printer)
{
  QTextDocument *d = document()->clone();
  if(highlighter) highlighter(d);
  printpreview(printer,d);
  delete d;
}
#endif

// ---------------------------------------------------------------------
PlainTextEditLn::PlainTextEditLn(QWidget *parent) : PlainTextEdit(parent)
{
  lineNumberArea = new LineNumberArea(this);
  document()->setDocumentMargin(4);   // space between the line numbers and the text

  setCursorWidth(config.CursorWidth);
  settabwidth();
  showNos=false;
  type="edit";

  connect(this, SIGNAL(cursorPositionChanged()), this, SLOT(highlightCurrentLine()));
  connect(this, SIGNAL(blockCountChanged(int)), this, SLOT(updateLineNumberAreaWidth(int)));
  connect(this, SIGNAL(updateRequest(QRect,int)), this, SLOT(updateLineNumberArea(QRect,int)));

  highlightCurrentLine();
  updateLineNumberAreaWidth(0);
}

// ---------------------------------------------------------------------
void PlainTextEditLn::highlightCurrentLine()
{
  QList<QTextEdit::ExtraSelection> extraSelections;

  if (!isReadOnly()) {
    QTextEdit::ExtraSelection selection;
    QColor lineColor = (type=="edit") ? config.EditHigh.color : config.ViewHigh.color;
    selection.format.setBackground(lineColor);
    selection.format.setProperty(QTextFormat::FullWidthSelection, true);
    selection.cursor = textCursor();
    selection.cursor.clearSelection();
    extraSelections.append(selection);
  }
  setExtraSelections(extraSelections);
}

// ---------------------------------------------------------------------
// a space, the numbers, and a margin with room for a breakpoint
int PlainTextEditLn::lineNumberAreaWidth()
{
  if (!showlineNumbers()) return 2;
  int digits = 1;
  int max = qMax(1, blockCount());
  while (max >= 10) {
    max /= 10;
    ++digits;
  }
  digits=qMax(2,digits);
  return digitwidth()*(digits+1) + fontMetrics().height();
}

// ---------------------------------------------------------------------
int PlainTextEditLn::digitwidth()
{
#ifdef QT512
  return fontMetrics().horizontalAdvance(QLatin1Char('9'));
#else
  return fontMetrics().width(QLatin1Char('9'));
#endif
}

// ---------------------------------------------------------------------
void PlainTextEditLn::lineNumberAreaPaintEvent(QPaintEvent *event)
{
  QPainter painter(lineNumberArea);
  QColor fillColor = (type=="edit") ? config.EditBack.color : config.ViewBack.color;
  painter.fillRect(event->rect(), fillColor);
  if (!showlineNumbers()) return;

  // weaker than the text, halfway to the background
  QColor c = (type=="edit") ? config.EditFore.color : config.ViewFore.color;
  painter.setPen(QColor((c.red()+fillColor.red())/2,(c.green()+fillColor.green())/2,
                        (c.blue()+fillColor.blue())/2));

  int h = fontMetrics().height();
  QTextBlock block = firstVisibleBlock();
  int blockNumber = block.blockNumber();
  int top = (int) blockBoundingGeometry(block).translated(contentOffset()).top();
  int bottom = top + (int) blockBoundingRect(block).height();
  while (block.isValid() && top <= event->rect().bottom()) {
    if (block.isVisible() && bottom >= event->rect().top()) {
      QString number = QString::number(blockNumber + 1);
      painter.drawText(0, top, lineNumberArea->width()-h, h, Qt::AlignRight, number);
    }
    block = block.next();
    top = bottom;
    bottom = top + (int) blockBoundingRect(block).height();
    ++blockNumber;
  }
}

// ---------------------------------------------------------------------
// the selection for the current line does not include the document margin
void PlainTextEditLn::paintEvent(QPaintEvent *e)
{
  if (!isReadOnly()) {
    QRect r = cursorRect();
    QPainter painter(viewport());
    painter.fillRect(0, r.top(), viewport()->width(), r.height(),
                     (type=="edit") ? config.EditHigh.color : config.ViewHigh.color);
  }
  PlainTextEdit::paintEvent(e);
}

// ---------------------------------------------------------------------
void PlainTextEditLn::resizeEvent(QResizeEvent *e)
{
  PlainTextEdit::resizeEvent(e);
  QRect cr = contentsRect();
  lineNumberArea->setGeometry(QRect(cr.left(),cr.top(),lineNumberAreaWidth(),cr.height()));
}

// ---------------------------------------------------------------------
// force resize event when setting linenos
void PlainTextEditLn::resizer()
{
  updateLineNumberAreaWidth(0);
  int w=size().width();
  int h=size().height();
  resize(w,h-1);
  resize(w,h);
}

// ---------------------------------------------------------------------
// in Qt5.10 setTabStopWidth was replaced by setTabStopDistance which
//  takes a real argument. The integer should be OK for most fixed fonts.
void PlainTextEditLn::settabwidth()
{
  int w=80;
  if (config.TabWidth >= 0)
    w=config.TabWidth * QFontMetrics(font()).averageCharWidth();
  setTabStopWidth(w);
}

// ---------------------------------------------------------------------
bool PlainTextEditLn::showlineNumbers()
{
  return (type=="edit") ? config.LineNos : showNos;
}

// ---------------------------------------------------------------------
void PlainTextEditLn::updateLineNumberAreaWidth(int newBlockCount)
{
  Q_UNUSED(newBlockCount);
  setViewportMargins(lineNumberAreaWidth(), 0, 0, 0);
}

// ---------------------------------------------------------------------
void PlainTextEditLn::updateLineNumberArea(const QRect &rect, int dy)
{
  if (!showlineNumbers()) return;
  if (dy)
    lineNumberArea->scroll(0, dy);
  else
    lineNumberArea->update(0, rect.y(), lineNumberArea->width(), rect.height());

  if (rect.contains(viewport()->rect()))
    updateLineNumberAreaWidth(0);
}

