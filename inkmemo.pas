{ LazInk - lightweight HTML-formatted text controls for Lazarus.

  TInkMemo: a scrollable multi-line viewer for formatted text - a log, a chat
  transcript, a page of help.  Each line of Lines is one paragraph of inline
  markup (<b> <i> <u> <s> <font ...> <sup> <sub> <br> <hr> <center> <right>
  <a href=> <img src="n"> ...), or of Markdown with TextFormat itfMarkdown.
  Lines can differ in height, and with WordWrap they re-flow to the width.

  It is drawn by the same engine as TInkPage, so its text is selected the
  way a browser's is - drag, double-click a word, triple-click a line,
  Ctrl+A and Ctrl+C - and it has the copy menu, find (Ctrl+F) and finger
  scrolling.  Its look is its Font, Color, Borders and LineSpacing, and a
  message added whole (AppendBlock) is laid out as a browser lays out a
  page whose only CSS is the memo's StyleSheet.

  It is a viewer, not an editor: text changes through Lines, the Append
  calls, InsertBlock, ReplaceBlock, DeleteBlock and LoadDocument.  Append
  keeps the view on the newest line when it was already showing the end,
  and leaves it alone when the reader has scrolled back.

  When to use it, and when not:
    - the program adds lines as things happen (a log, a chat, an event
      history)                                          -> TInkMemo
    - an author wrote a whole document (help, release notes, a README) with
      headings, lists, code and pictures               -> TInkPage
    - the user writes and formats the text             -> TInkRichEdit
    - each line is an item the user picks or renames   -> TInkListBox
  If you would call Append, it is a memo; if you would call LoadFromFile,
  it is a page.

  SPDX-License-Identifier: 0BSD; see LICENSE.
}
unit InkMemo;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, ImgList, LCLType, LCLIntf,
  Types, InkDraw, InkMarkdown, InkPage, InkCopyMenu, InkDOM;

type
  TInkMemoLinkEvent = procedure(Sender: TObject; LineIndex: integer; const LinkName: string) of object;

  { what one entry of the memo is: its line of Lines holds the source }
  TInkMemoEntry = record
    { itfHTML/itfMarkdown as an override; UseFormat False follows the
      memo's own TextFormat }
    Format: TInkTextFormat;
    UseFormat: boolean;
    { shown exactly as written, markup and all }
    Plain: boolean;
    { a whole message laid out like a fragment of a page - paragraphs,
      lists, quotes, fenced code - instead of one line of inline markup }
    Block: boolean;
    { a band behind the entry, and an inset, so a question can be set
      apart from an answer }
    Color: TColor;
    Indent: integer;
  end;

  { TInkMemo }

  TInkMemo = class(TInkCustomPage)
  private
    FLines: TStringList;
    FEntries: array of TInkMemoEntry;
    FHTMLScale: integer;
    FSuperSubScriptRatio: double;
    FShowSelection: boolean;
    FWordWrap: boolean;
    FLineSpacing: integer;
    FBorders: TInkBorders;
    FNoBorders: TInkBorders;
    FImages: TCustomImageList;
    FLinkStyle: TInkLinkStyle;
    FLinkHoverStyle: TInkLinkStyle;
    FAlternateColor, FHoverColor: TColor;
    { the entry under the pointer, -1 for none - see HoverColor }
    FHoverEntry: integer;
    FAutoOpenLink: boolean;
    FHoverLine: integer;     // -1 when the mouse is not over a link
    FHoverBlock: integer;    // the block it is in
    FHoverIndex: integer;    // ordinal of that link within its block
    FHoverHref: string;
    FHoverLinkText: string;
    FOnLinkClick: TInkMemoLinkEvent;
    FOnLinkEnter: TInkMemoLinkEvent;
    FOnLinkLeave: TInkMemoLinkEvent;
    FOnLinkRightClick: TInkMemoLinkEvent;
    FUpdateCount: integer;
    { the view while entries change: following the end, or an item and
      how far into it the view's top is }
    FViewKept, FFollow: boolean;
    FAnchor: TObject;
    FAnchorOffset: integer;
    function GetLines: TStrings;
    procedure SetLines(AValue: TStrings);
    procedure LinesChanged(Sender: TObject);
    procedure SetHTMLScale(AValue: integer);
    procedure SetSuperSubScriptRatio(AValue: double);
    procedure SetWordWrap(AValue: boolean);
    procedure SetLineSpacing(AValue: integer);
    procedure SetBorders(AValue: TInkBorders);
    procedure SetImages(AValue: TCustomImageList);
    procedure SetLinkStyle(AValue: TInkLinkStyle);
    procedure SetLinkHoverStyle(AValue: TInkLinkStyle);
    procedure SetAlternateColor(AValue: TColor);
    procedure SetHoverColor(AValue: TColor);
    { the band behind entry AIndex: its own color, else HoverColor under the
      pointer, else AlternateColor on every other entry }
    function BandOf(AIndex: integer; AColor: TColor): TColor;
    { every block's band decided again, and the memo repainted }
    { gives the bands from entry AFrom on their colors again (see BandOf) }
    procedure Reband(AFrom: integer = 0);
    { whether an entry's band depends on its place or the pointer }
    function Banded: boolean;
    procedure SubPropChanged(Sender: TObject);
    function MakeLine(AIndex: integer): TInkPageBlock;
    function AtEnd: boolean;
    function DefaultEntry: TInkMemoEntry;
    function EntryFormat(const E: TInkMemoEntry): TInkTextFormat;
    function BlockEntry(AFormat: TInkTextFormat; AColor: TColor; AIndent: integer): TInkMemoEntry;
    procedure MakeEntry(AIndex: integer);
    procedure InsertEntry(AIndex: integer; const AText: string; const E: TInkMemoEntry);
    procedure ReplaceEntry(AIndex: integer; const AText: string; const E: TInkMemoEntry);
    function ItemTop(AItem: TObject): integer;
    { before a change: whether the view follows the end, else the item at
      its top; after: the view put back there, laid out once }
    procedure KeepView;
    procedure RestoreView;
    procedure MemoStyler;
  protected
    function EntryBand(AEntry: integer): TColor; override;
    procedure Parse; override;
    procedure LayoutColumn(out ALeft, AWidth: integer); override;
    procedure StyleBlock(B: TInkPageBlock); override;
    procedure StyleSection(S: TInkTreeSection); override;
    function Options: THTMLOptions; override;
    function BlockOptions(Index: integer): THTMLOptions; override;
    procedure LinkClicked(const Link: TInkLinkInfo); override;
    procedure HoverChanged(ABlock: integer; const AHit: THTMLHitInfo); override;
    function CopyBlockCaption(AIndex: integer): string; override;
    function MenuBlockText(AIndex: integer): string; override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: integer); override;
    procedure MouseLeave; override;
    { the messages are styled with the font: it changes, and the memo is
      read again }
    procedure FontChanged(Sender: TObject); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { adds a line at the end; the view follows it if it was at the end }
    procedure Append(const ALine: string);
    { text that must never be read as markup, shown exactly as written -
      what a stranger or a model wrote }
    procedure AppendPlain(const AText: string);
    { A whole message as ONE entry, laid out like a fragment of a page:
      paragraphs, lists, quotes, tables, fenced code through
      OnHighlightCode.  AColor puts a band behind it and AIndent sets it
      in, so a question reads apart from an answer. }
    procedure AppendBlock(const AText: string; AFormat: TInkTextFormat; AColor: TColor = clNone; AIndent: integer = 0);
    { replaces the last entry's text and lays out only that entry - for an
      answer arriving a word at a time.  The view follows only when it was
      already at the end, and a selection elsewhere stays put. }
    procedure ReplaceLast(const AText: string);
    { An entry put in at AIndex (0 is the top), laid out as AppendBlock
      lays one out - for older messages loaded above.  The reader keeps
      seeing what they were looking at. }
    procedure InsertBlock(AIndex: integer; const AText: string; AFormat: TInkTextFormat; AColor: TColor = clNone; AIndent: integer = 0);
    { entry AIndex's text replaced, laid out as AppendBlock lays one out -
      an edited message, a new reaction.  Only that entry is laid out again
      and the view does not jump.  An index out of range does nothing. }
    procedure ReplaceBlock(AIndex: integer; const AText: string; AFormat: TInkTextFormat; AColor: TColor = clNone; AIndent: integer = 0);
    { entry AIndex taken out; an index out of range does nothing }
    procedure DeleteBlock(AIndex: integer);
    { Changes between BeginUpdate and EndUpdate are laid out once, at
      EndUpdate, and the view kept across all of them - for fifty older
      messages put in at the top in a row. }
    procedure BeginUpdate;
    procedure EndUpdate;
    { the entry under a client point, -1 for none - for "Copy this answer"
      on a right click }
    function EntryAt(X, Y: integer): integer;
    { entry AIndex with all markup stripped, however many paragraphs }
    function GetEntryText(AIndex: integer): string;
    { one complete HTML or Markdown document as the only line - a table or
      a list cannot be split across lines }
    procedure LoadDocument(const ADocument: string);
    { every entry gone, and the pictures decoded for them forgotten }
    procedure Clear;
    { line ALine with all markup stripped }
    function GetPlainText(ALine: integer): string;
    { the whole text with all markup stripped, a line each }
    function PlainText: string;
    procedure SaveAsPlain(const FileName: string);
    procedure SaveAsHTML(const FileName: string);
    { as on TInkPage; the view stays at the end when it was there, else on
      what the reader was looking at }
    procedure ResourceChanged(const URL: string); override;
    { how many lines there are }
    function Count: integer;
    { The href under the mouse, '' when none }
    property HoverLink: string read FHoverHref;
    property HoverLinkText: string read FHoverLinkText;
  published
    property TextFormat;
    { CSS applied to every AppendBlock entry after the memo's own rules, so
      these win: hide, space and color the parts of a message's HTML }
    property StyleSheet;
    { the entries, one per line, each read as TextFormat says }
    property Lines: TStrings read GetLines write SetLines;
    property HighlightCode;
    property OnHighlightCode;
    property CodeHeader;
    property CodeLineNumbers;
    property CodeFoldLines;
    property CodeActions;
    property OnCodeAction;
    { the text's size, in percent of Font }
    property HTMLScale: integer read FHTMLScale write SetHTMLScale default 100;
    { the size of <sup> and <sub> text as a fraction of the font's size }
    property SuperSubScriptRatio: double read FSuperSubScriptRatio write SetSuperSubScriptRatio;
    { kept so forms from before selection existed still load; text is now
      selected with the mouse whatever this says }
    property ShowSelection: boolean read FShowSelection write FShowSelection default False;
    { extra pixels between the lines inside one line of Lines }
    property LineSpacing: integer read FLineSpacing write SetLineSpacing default 0;
    { Left and Right are margins beside the text; Top and Bottom are space
      above and below every line of Lines }
    property Borders: TInkBorders read FBorders write SetBorders;
    { Supplies <img src="n">, where n is an index into this list. }
    property Images: TCustomImageList read FImages write SetImages;
    { Asked for the bytes of every <img src> in an AppendBlock entry, with
      src as written: write them to Destination and set Handled.  A picture
      fetched later is shown by calling ResourceChanged with the URL. }
    property OnResource;
    property ResourceRoot;
    property LinkSchemes;
    { how a link is drawn }
    property LinkStyle: TInkLinkStyle read FLinkStyle write SetLinkStyle;
    { how a link is drawn while the pointer is over it }
    property LinkHoverStyle: TInkLinkStyle read FLinkHoverStyle write SetLinkHoverStyle;
    { A band behind every other entry, so a list of messages reads in
      stripes; clNone for none.  An entry's own color (AppendBlock's AColor)
      wins. }
    property AlternateColor: TColor read FAlternateColor write SetAlternateColor default clNone;
    { A band behind the entry under the pointer, for a list of messages;
      clNone for none.  An entry's own color wins. }
    property HoverColor: TColor read FHoverColor write SetHoverColor default clNone;
    { Open a clicked link with the system browser. Only applies when no
      OnLinkClick handler is assigned - a handler always wins. }
    property AutoOpenLink: boolean read FAutoOpenLink write FAutoOpenLink default False;
    { a link in line LineIndex was clicked; LinkName is its href }
    property OnLinkClick: TInkMemoLinkEvent read FOnLinkClick write FOnLinkClick;
    { the pointer moved onto a link in line LineIndex }
    property OnLinkEnter: TInkMemoLinkEvent read FOnLinkEnter write FOnLinkEnter;
    { the pointer left the link it was over }
    property OnLinkLeave: TInkMemoLinkEvent read FOnLinkLeave write FOnLinkLeave;
    { a link in line LineIndex was clicked with the right button }
    property OnLinkRightClick: TInkMemoLinkEvent read FOnLinkRightClick write FOnLinkRightClick;
    { the element under a click or the pointer, as on TInkPage; in a memo
      the element belongs to its entry's document (Block().Entry says
      which entry a block is from) }
    property OnElementClick;
    property OnElementHover;
    { Re-flow each line to the width.  Off, a long line is cut off at the
      right edge. }
    property WordWrap: boolean read FWordWrap write SetWordWrap default False;
    property DragScroll;
    property FlickScroll;
    property MouseDrag;
    property ScrollBars;
    property SelectionColor;
    property Zoom;
    property OnZoom;
    { ScrollY changed - by the wheel, the bar, the keys, a finger or code.
      At ScrollY 0 the reader is at the top, where older entries can be
      loaded with InsertBlock. }
    property OnScroll;
    property OnSelectionChange;
    property CopyMenu;
    property OnCopyMenu;
    property PopupMenu;
    property Align;
    property Anchors;
    property BorderSpacing;
    property BorderStyle;
    property Color;
    property Constraints;
    property Enabled;
    property Font;
    property Hint;
    property ParentColor;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property TabStop default True;
    property TabOrder;
    property Visible;
    property OnClick;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnUTF8KeyPress;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnResize;
  end;

implementation

uses
  Math;

  { TInkMemo }

constructor TInkMemo.Create(AOwner: TComponent);
begin
  FLines := TStringList.Create;
  inherited Create(AOwner);
  FLines.OnChange := @LinesChanged;
  FHTMLScale := 100;
  FSuperSubScriptRatio := 0.7;
  FWordWrap := False;
  FHoverLine := -1;
  FHoverBlock := -1;
  FHoverEntry := -1;
  FAlternateColor := clNone;
  FHoverColor := clNone;
  FBorders := TInkBorders.Create;
  FBorders.OnChange := @SubPropChanged;
  FNoBorders := TInkBorders.Create;
  FLinkStyle := TInkLinkStyle.Create(False);
  FLinkStyle.OnChange := @SubPropChanged;
  FLinkHoverStyle := TInkLinkStyle.Create(True);
  FLinkHoverStyle.OnChange := @SubPropChanged;
  { a memo is text first: the mouse selects, like any memo }
  Width := 300;
  Height := 150;
  Color := clWindow;
  Font.Color := clWindowText;
  Font.Size := 0;
  ParentFont := True;
end;

destructor TInkMemo.Destroy;
begin
  FLines.OnChange := nil;
  inherited Destroy;
  FreeAndNil(FLines);
  FreeAndNil(FBorders);
  FreeAndNil(FNoBorders);
  FreeAndNil(FLinkStyle);
  FreeAndNil(FLinkHoverStyle);
end;

function TInkMemo.DefaultEntry: TInkMemoEntry;
begin
  Result := Default(TInkMemoEntry);
  Result.Color := clNone;
end;

function TInkMemo.EntryFormat(const E: TInkMemoEntry): TInkTextFormat;
begin
  if E.Plain then Exit(itfPlain);
  if E.UseFormat then Result := E.Format
  else
    Result := TextFormat;
end;

function TInkMemo.MakeLine(AIndex: integer): TInkPageBlock;
begin
  Result := TInkPageBlock.Create;
  Result.Tag := 'line';
  Result.Source := InkToHTML(FLines[AIndex], EntryFormat(FEntries[AIndex]));
end;

{ the styler the messages are styled with: the browser's sheet, the
  memo's, which lets a message sit flush in its entry, then the host's }
procedure TInkMemo.MemoStyler;
begin
  ResetStyler;
  Styler.MediumFont := Max(1, Round(ControlFontPixels * FHTMLScale / 100));
  Styler.AddSheet(ImageFitSheet);
  Styler.AddSheet(MarkdownSheet);
  Styler.AddSheet('html, body { margin: 0; padding: 0 } ' + 'body > :first-child { margin-top: 0 } body > :last-child { margin-bottom: 0 }');
  if StyleSheet.Count > 0 then Styler.AddSheet(StyleSheet.Text);
end;

{ entry AIndex as the memo's item AIndex: a line of inline markup, or a
  message laid out whole as a small document - paragraphs, lists, quotes,
  tables and fenced code as on a page }
procedure TInkMemo.MakeEntry(AIndex: integer);
var
  S: string;
begin
  { the styler also sets the canvas's color, lines of markup or not }
  if Styler = nil then MemoStyler;
  if FEntries[AIndex].Block then
  begin
    if EntryFormat(FEntries[AIndex]) = itfMarkdown then S := MarkdownToHTML(FLines[AIndex])
    else
      S := FLines[AIndex];
    InsertSection(AIndex, InkParseHTML('<!doctype html>' + S), True);
  end
  else
    InsertLine(AIndex, MakeLine(AIndex));
end;

{ every entry's items, and the view stays where it was }
procedure TInkMemo.Parse;
var
  I: integer;
begin
  if FLines = nil then Exit;
  { the items go; a view kept on one of them is kept on nothing, and the
    entry under the pointer is known again at its next move }
  FAnchor := nil;
  FHoverEntry := -1;
  BeginDocument;
  MemoStyler;
  if Length(FEntries) <> FLines.Count then
  begin
    I := Length(FEntries);
    SetLength(FEntries, FLines.Count);
    while I < Length(FEntries) do
    begin
      FEntries[I] := DefaultEntry;
      Inc(I);
    end;
  end;
  for I := 0 to FLines.Count - 1 do
    MakeEntry(I);
  InvalidateLayout(0);
end;

procedure TInkMemo.LinesChanged(Sender: TObject);
var
  I: integer;
begin
  { Lines changed from outside: every entry is an ordinary line again.
    The entry kinds live with AppendPlain, AppendBlock and ReplaceLast,
    which keep them while they edit Lines. }
  SetLength(FEntries, FLines.Count);
  for I := 0 to High(FEntries) do
    FEntries[I] := DefaultEntry;
  Parse;
end;

{ at the end, or everything fits - then new lines are followed, as in a
  terminal }
function TInkMemo.AtEnd: boolean;
begin
  Layout;
  Result := ScrollY >= ContentHeight - ClientHeight - 2;
end;

function TInkMemo.ItemTop(AItem: TObject): integer;
begin
  if AItem is TInkTreeSection then Result := TInkTreeSection(AItem).Top
  else
    Result := TInkPageBlock(AItem).Bounds.Top;
end;

procedure TInkMemo.KeepView;
var
  Lo, Hi, Mid: integer;
begin
  if FViewKept then Exit;
  FViewKept := True;
  FFollow := AtEnd;
  FHoverBlock := -1;
  FAnchor := nil;
  if ItemCount = 0 then Exit;
  { the last item whose top is at or above the view's }
  Lo := 0;
  Hi := ItemCount - 1;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi + 1) div 2;
    if ItemTop(PageItem(Mid)) <= ScrollY then Lo := Mid
    else
      Hi := Mid - 1;
  end;
  FAnchor := PageItem(Lo);
  FAnchorOffset := ScrollY - ItemTop(FAnchor);
end;

procedure TInkMemo.RestoreView;
begin
  if (FUpdateCount > 0) or not FViewKept then Exit;
  FViewKept := False;
  Layout;
  if FFollow then ScrollTo(MaxInt)
  else if FAnchor <> nil then ScrollTo(ItemTop(FAnchor) + FAnchorOffset);
end;

procedure TInkMemo.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TInkMemo.EndUpdate;
begin
  if FUpdateCount > 0 then Dec(FUpdateCount);
  RestoreView;
end;

{ one new entry and only its blocks laid out; the entries after it are
  only moved }
procedure TInkMemo.InsertEntry(AIndex: integer; const AText: string; const E: TInkMemoEntry);
begin
  KeepView;
  FLines.OnChange := nil;
  try
    FLines.Insert(AIndex, AText);
  finally
    FLines.OnChange := @LinesChanged;
  end;
  SetLength(FEntries, FLines.Count - 1);
  Insert(E, FEntries, AIndex);
  { a memo filled before it had a styler gets one now }
  if ItemCount <> FLines.Count - 1 then Parse
  else
    MakeEntry(AIndex);
  { the entries after it moved down one: the pointer stays on the same
    one, and every other band keeps its stripe }
  if FHoverEntry >= AIndex then Inc(FHoverEntry);
  if (AIndex < FLines.Count - 1) and Banded then Reband(AIndex);
  RestoreView;
end;

{ only entry AIndex is rebuilt and laid out; everything before it - and a
  selection in it - stays exactly where it was }
procedure TInkMemo.ReplaceEntry(AIndex: integer; const AText: string; const E: TInkMemoEntry);
var
  Old: TObject;
begin
  KeepView;
  FLines.OnChange := nil;
  try
    FLines[AIndex] := AText;
  finally
    FLines.OnChange := @LinesChanged;
  end;
  FEntries[AIndex] := E;
  if ItemCount <> FLines.Count then Parse
  else
  begin
    Old := PageItem(AIndex);
    DeleteItem(AIndex, True);
    MakeEntry(AIndex);
    if FAnchor = Old then FAnchor := PageItem(AIndex);
  end;
  RestoreView;
end;

procedure TInkMemo.Append(const ALine: string);
begin
  InsertEntry(FLines.Count, ALine, DefaultEntry);
end;

procedure TInkMemo.AppendPlain(const AText: string);
var
  E: TInkMemoEntry;
begin
  E := DefaultEntry;
  E.Plain := True;
  InsertEntry(FLines.Count, AText, E);
end;

function TInkMemo.BlockEntry(AFormat: TInkTextFormat; AColor: TColor; AIndent: integer): TInkMemoEntry;
begin
  Result := DefaultEntry;
  Result.Block := True;
  Result.Format := AFormat;
  Result.UseFormat := True;
  Result.Color := AColor;
  Result.Indent := Max(0, AIndent);
end;

procedure TInkMemo.AppendBlock(const AText: string; AFormat: TInkTextFormat; AColor: TColor; AIndent: integer);
begin
  InsertEntry(FLines.Count, AText, BlockEntry(AFormat, AColor, AIndent));
end;

procedure TInkMemo.InsertBlock(AIndex: integer; const AText: string; AFormat: TInkTextFormat; AColor: TColor; AIndent: integer);
begin
  InsertEntry(EnsureRange(AIndex, 0, FLines.Count), AText, BlockEntry(AFormat, AColor, AIndent));
end;

procedure TInkMemo.ReplaceBlock(AIndex: integer; const AText: string; AFormat: TInkTextFormat; AColor: TColor; AIndent: integer);
begin
  if (AIndex < 0) or (AIndex >= FLines.Count) then Exit;
  ReplaceEntry(AIndex, AText, BlockEntry(AFormat, AColor, AIndent));
end;

procedure TInkMemo.DeleteBlock(AIndex: integer);
begin
  if (AIndex < 0) or (AIndex >= FLines.Count) then Exit;
  KeepView;
  FLines.OnChange := nil;
  try
    FLines.Delete(AIndex);
  finally
    FLines.OnChange := @LinesChanged;
  end;
  Delete(FEntries, AIndex, 1);
  if ItemCount <> FLines.Count + 1 then Parse
  else
  begin
    { a view kept on the entry going is kept on the one after it }
    if FAnchor = PageItem(AIndex) then
    begin
      FAnchor := nil;
      FAnchorOffset := 0;
      if AIndex + 1 < ItemCount then FAnchor := PageItem(AIndex + 1);
    end;
    DeleteItem(AIndex);
  end;
  { the entries after it moved up one, see InsertEntry }
  if FHoverEntry = AIndex then FHoverEntry := -1
  else if FHoverEntry > AIndex then Dec(FHoverEntry);
  if (AIndex < FLines.Count) and Banded then Reband(AIndex);
  RestoreView;
end;

procedure TInkMemo.ReplaceLast(const AText: string);
var
  N: integer;
begin
  N := FLines.Count - 1;
  if N < 0 then
  begin
    Append(AText);
    Exit;
  end;
  if FLines[N] = AText then Exit;
  ReplaceEntry(N, AText, FEntries[N]);
end;

{ The entry at Y, counting the gaps: the space between two blocks of one
  entry is that entry's, and the strip between two entries goes to the
  nearer one, so a pointer crossing it never leaves every entry (the hover
  band flickered on the way down a list).  Above the first entry and
  below the last there is no entry. }
function TInkMemo.EntryAt(X, Y: integer): integer;
var
  I, DocY, PrevEntry, PrevBottom: integer;
  R: TRect;
begin
  Result := -1;
  Layout;
  DocY := Y + ScrollY;
  PrevEntry := -1;
  PrevBottom := 0;
  for I := 0 to BlockCount - 1 do
  begin
    R := Block(I).Bounds;
    if DocY < R.Top then
    begin
      if PrevEntry < 0 then Exit;
      if (Block(I).Entry = PrevEntry) or (DocY - PrevBottom < R.Top - DocY) then Exit(PrevEntry);
      Exit(Block(I).Entry);
    end;
    if DocY < R.Bottom then Exit(Block(I).Entry);
    PrevEntry := Block(I).Entry;
    PrevBottom := R.Bottom;
  end;
end;

function TInkMemo.EntryBand(AEntry: integer): TColor;
begin
  Result := clNone;
  if (AEntry >= 0) and (AEntry <= High(FEntries)) then Result := BandOf(AEntry, FEntries[AEntry].Color);
end;

function TInkMemo.GetEntryText(AIndex: integer): string;
var
  I: integer;
begin
  Result := '';
  if (AIndex < 0) or (AIndex >= FLines.Count) then Exit;
  Layout;
  for I := 0 to BlockCount - 1 do
    if Block(I).Entry = AIndex then
    begin
      if Result <> '' then Result := Result + LineEnding;
      Result := Result + BlockText(I);
    end;
end;

procedure TInkMemo.LoadDocument(const ADocument: string);
begin
  FLines.BeginUpdate;
  try
    FLines.Clear;
    FLines.Add(ADocument);
  finally
    FLines.EndUpdate
  end;
end;

procedure TInkMemo.Clear;
begin
  FLines.Clear;
  ClearPictures;
end;

function TInkMemo.Count: integer;
begin
  Result := FLines.Count;
end;

function TInkMemo.GetLines: TStrings;
begin
  Result := FLines;
end;

procedure TInkMemo.SetLines(AValue: TStrings);
begin
  FLines.Assign(AValue);
end;

procedure TInkMemo.SubPropChanged(Sender: TObject);
begin
  InvalidateLayout(0);
end;

procedure TInkMemo.SetHTMLScale(AValue: integer);
begin
  AValue := EnsureRange(AValue, 10, 1000);
  if FHTMLScale = AValue then Exit;
  FHTMLScale := AValue;
  { the messages are styled at the scale }
  Parse;
end;

procedure TInkMemo.SetSuperSubScriptRatio(AValue: double);
begin
  if FSuperSubScriptRatio = AValue then Exit;
  FSuperSubScriptRatio := AValue;
  SubPropChanged(nil);
end;

procedure TInkMemo.SetWordWrap(AValue: boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  SubPropChanged(nil);
end;

procedure TInkMemo.SetLineSpacing(AValue: integer);
begin
  if FLineSpacing = AValue then Exit;
  FLineSpacing := AValue;
  SubPropChanged(nil);
end;

procedure TInkMemo.SetBorders(AValue: TInkBorders);
begin
  FBorders.Assign(AValue);
end;

procedure TInkMemo.SetLinkStyle(AValue: TInkLinkStyle);
begin
  FLinkStyle.Assign(AValue);
end;

procedure TInkMemo.SetLinkHoverStyle(AValue: TInkLinkStyle);
begin
  FLinkHoverStyle.Assign(AValue);
end;

procedure TInkMemo.SetImages(AValue: TCustomImageList);
begin
  if FImages = AValue then Exit;
  if FImages <> nil then FImages.RemoveFreeNotification(Self);
  FImages := AValue;
  if FImages <> nil then FImages.FreeNotification(Self);
  SubPropChanged(nil);
end;

procedure TInkMemo.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    FImages := nil;
    SubPropChanged(nil);
  end;
end;

procedure TInkMemo.ResourceChanged(const URL: string);
begin
  KeepView;
  inherited ResourceChanged(URL);
  RestoreView;
end;

{ --- how it is laid out and drawn --------------------------------------- }

procedure TInkMemo.LayoutColumn(out ALeft, AWidth: integer);
begin
  ALeft := FBorders.Left;
  AWidth := Max(20, ClientWidth - ScrollBar.Width - FBorders.Left - FBorders.Right);
end;

function TInkMemo.BandOf(AIndex: integer; AColor: TColor): TColor;
begin
  Result := AColor;
  if Result <> clNone then Exit;
  if (FHoverColor <> clNone) and (AIndex >= 0) and (AIndex = FHoverEntry) then Exit(FHoverColor);
  if (FAlternateColor <> clNone) and (AIndex >= 0) and Odd(AIndex) then Result := FAlternateColor;
end;

function TInkMemo.Banded: boolean;
begin
  Result := (FAlternateColor <> clNone) or (FHoverColor <> clNone);
end;

procedure TInkMemo.Reband(AFrom: integer);
var
  I: integer;
  B: TInkPageBlock;
  C: TColor;
begin
  for I := 0 to BlockCount - 1 do
  begin
    B := Block(I);
    if B.Entry < AFrom then Continue;
    { a background of its own stays: a code block's shade }
    if B.OwnBack <> clNone then
    begin
      B.BackColor := B.OwnBack;
      Continue;
    end;
    C := clNone;
    if (B.Entry >= 0) and (B.Entry <= High(FEntries)) then C := FEntries[B.Entry].Color;
    B.BackColor := BandOf(B.Entry, C);
  end;
  Invalidate;
end;

procedure TInkMemo.SetAlternateColor(AValue: TColor);
begin
  if FAlternateColor = AValue then Exit;
  FAlternateColor := AValue;
  Reband;
end;

procedure TInkMemo.SetHoverColor(AValue: TColor);
begin
  if FHoverColor = AValue then Exit;
  FHoverColor := AValue;
  Reband;
end;

procedure TInkMemo.MouseMove(Shift: TShiftState; X, Y: integer);
var
  E: integer;
begin
  inherited MouseMove(Shift, X, Y);
  if FHoverColor = clNone then Exit;
  E := EntryAt(X, Y);
  if E = FHoverEntry then Exit;
  FHoverEntry := E;
  Reband;
end;

procedure TInkMemo.MouseLeave;
begin
  inherited MouseLeave;
  if FHoverEntry < 0 then Exit;
  FHoverEntry := -1;
  if FHoverColor <> clNone then Reband;
end;

procedure TInkMemo.StyleBlock(B: TInkPageBlock);
var
  E: TInkMemoEntry;
begin
  E := DefaultEntry;
  if (B.Entry >= 0) and (B.Entry <= High(FEntries)) then E := FEntries[B.Entry];
  B.Indent := E.Indent;
  { negative: pixels, the way every other block spells its size - positive
    read as points and drew the memo's text a third too big.  The control's
    own size: the renderer applies HTMLScale and the zoom (Options) }
  B.PointSize := -ControlFontPixels(False);
  B.Bold := False;
  B.FaceName := '';
  B.Pre := False;
  B.NoWrap := not FWordWrap;
  B.TextColor := FontInk;
  B.Padding := 0;
  B.GapBefore := FBorders.Top;
  B.GapAfter := FBorders.Bottom;
  B.BackColor := BandOf(B.Entry, E.Color);
end;

procedure TInkMemo.StyleSection(S: TInkTreeSection);
var
  E: TInkMemoEntry;
begin
  E := DefaultEntry;
  if (S.Item >= 0) and (S.Item <= High(FEntries)) then E := FEntries[S.Item];
  S.GapBefore := FBorders.Top;
  S.GapAfter := FBorders.Bottom;
  S.Indent := E.Indent;
end;

function TInkMemo.Options: THTMLOptions;
begin
  { the borders are the layout's business here, not the renderer's }
  Result := InkOptions(FSuperSubScriptRatio, Round(FHTMLScale * Zoom / 100), FLineSpacing, FNoBorders, FImages, FLinkStyle, FLinkHoverStyle, 0);
end;

function TInkMemo.BlockOptions(Index: integer): THTMLOptions;
begin
  { the block's own say first - a code block in an entry never wraps, and
    a block entry keeps its line height - as on a page }
  Result := inherited BlockOptions(Index);
  { the hovered link only lights up in the block it is actually in }
  if Index = FHoverBlock then Result.HoverIndex := FHoverIndex;
end;

function TInkMemo.CopyBlockCaption(AIndex: integer): string;
begin
  Result := SInkCopyLine;
  if (AIndex >= 0) and (AIndex < BlockCount) then
    if FEntries[Block(AIndex).Entry].Block then Result := SInkCopyMessage;
end;

function TInkMemo.MenuBlockText(AIndex: integer): string;
begin
  if (AIndex >= 0) and (AIndex < BlockCount) and FEntries[Block(AIndex).Entry].Block then
    { the whole message, not the paragraph the mouse happened to be on }
    Result := GetEntryText(Block(AIndex).Entry)
  else
    Result := inherited MenuBlockText(AIndex);
end;

{ --- links -------------------------------------------------------------- }

{ Hover is tracked as (line, ordinal-of-link-on-that-line), so two links with
  the same target still light up one at a time. }
procedure TInkMemo.HoverChanged(ABlock: integer; const AHit: THTMLHitInfo);
var
  OldLine: integer;
  OldLink: string;
begin
  OldLine := FHoverLine;
  OldLink := FHoverHref;
  if (OldLine >= 0) and Assigned(FOnLinkLeave) then
    FOnLinkLeave(Self, OldLine, OldLink);
  if AHit.OnLink and (ABlock >= 0) then
  begin
    FHoverLine := Block(ABlock).Entry;
    FHoverBlock := ABlock;
    FHoverIndex := AHit.LinkIndex;
    FHoverHref := LinkHref(AHit);
    FHoverLinkText := AHit.LinkText;
    if Assigned(FOnLinkEnter) then FOnLinkEnter(Self, FHoverLine, FHoverHref);
  end
  else
  begin
    FHoverLine := -1;
    FHoverBlock := -1;
    FHoverIndex := 0;
    FHoverHref := '';
    FHoverLinkText := '';
  end;
  Invalidate;
end;

procedure TInkMemo.LinkClicked(const Link: TInkLinkInfo);
begin
  if Assigned(FOnLinkClick) then
    FOnLinkClick(Self, Block(Link.Block).Entry, Link.Href)
  else if FAutoOpenLink then
    OpenURL(Link.URL);
end;

procedure TInkMemo.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button = mbRight) and (FHoverLine >= 0) and (FHoverHref <> '') and Assigned(FOnLinkRightClick) then
    FOnLinkRightClick(Self, FHoverLine, FHoverHref);
end;

procedure TInkMemo.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  if Styler <> nil then Parse;
end;

{ --- text --------------------------------------------------------------- }

function TInkMemo.GetPlainText(ALine: integer): string;
begin
  if (ALine < 0) or (ALine >= FLines.Count) then
    Result := ''
  else if FEntries[ALine].Block then
    Result := GetEntryText(ALine)
  else
    Result := HTMLPlainText(InkToHTML(FLines[ALine], EntryFormat(FEntries[ALine])));
end;

function TInkMemo.PlainText: string;
var
  SL: TStringList;
  I: integer;
begin
  SL := TStringList.Create;
  try
    for I := 0 to FLines.Count - 1 do
      SL.Add(GetPlainText(I));
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

procedure TInkMemo.SaveAsPlain(const FileName: string);
var
  SL: TStringList;
  I: integer;
begin
  SL := TStringList.Create;
  try
    for I := 0 to FLines.Count - 1 do
      SL.Add(GetPlainText(I));
    SL.SaveToFile(FileName);
  finally
    SL.Free;
  end;
end;

procedure TInkMemo.SaveAsHTML(const FileName: string);
var
  SL: TStringList;
  I: integer;
begin
  SL := TStringList.Create;
  try
    for I := 0 to FLines.Count - 1 do
      SL.Add(InkToHTML(FLines[I], TextFormat));
    SL.SaveToFile(FileName);
  finally
    SL.Free;
  end;
end;

end.
