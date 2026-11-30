{ The right-click copy menu LazInk's display controls share.
  SPDX-License-Identifier: 0BSD

  Text drawn on a canvas cannot be selected by the platform, so each
  display control offers its words through this menu instead: Copy (what
  is selected), Copy this paragraph (or line, or item - whatever is under
  the pointer), Copy link address when the pointer is on one, Copy all and
  Select all.  A control that has CopyMenu switched off, or a PopupMenu of
  its own, does not show it.  OnCopyMenu lets a program add items: the menu
  is built afresh each time it opens, and the event comes after the
  standard items are in. }
unit InkCopyMenu;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Controls, StdCtrls, Menus;

resourcestring
  SInkCopy = 'Copy';
  SInkCopyAll = 'Copy all';
  SInkCopyParagraph = 'Copy this paragraph';
  SInkCopyLine = 'Copy this line';
  SInkCopyMessage = 'Copy this message';
  SInkCopyItem = 'Copy this item';
  SInkCopyLink = 'Copy link address';
  SInkSelectAll = 'Select all';

type
  { Menu has the standard items in it already; X, Y is where it opens, in
    the control's client coordinates }
  TInkCopyMenuEvent = procedure(Sender: TObject; Menu: TPopupMenu; X, Y: integer) of object;
  TInkItemTextFunc = function(Index: integer): string of object;

  { What the menu shows and copies.  An empty text leaves its item out,
    except Selection, whose item is shown grayed when CanSelect is set. }
  TInkCopyTexts = record
    Selection, SelectionHTML, Block, BlockCaption, Link, All: string;
    CanSelect: boolean;
    SelectAll: TNotifyEvent;
  end;

  TInkCopyMenu = class(TComponent)
  private
    FMenu: TPopupMenu;
    FTexts: TInkCopyTexts;
    procedure CopySelection(Sender: TObject);
    procedure CopyBlock(Sender: TObject);
    procedure CopyLink(Sender: TObject);
    procedure CopyAll(Sender: TObject);
    procedure SelectAll(Sender: TObject);
    function Add(const ACaption: string; AHandler: TNotifyEvent): TMenuItem;
  public
    constructor Create(AOwner: TComponent); override;
    { fills the menu for Texts and lets the program add to it }
    procedure Build(ASender: TObject; const ATexts: TInkCopyTexts; X, Y: integer; AOnMenu: TInkCopyMenuEvent);
    { Build, then open it beside the pointer }
    procedure Show(AControl: TControl; const ATexts: TInkCopyTexts; X, Y: integer; AOnMenu: TInkCopyMenuEvent);
    property Menu: TPopupMenu read FMenu;
  end;

{ Text for the clipboard, with HTML beside it when there is some.  Both
  go on in one step and replace what was there, and the program that
  pastes takes the one it reads best.  AHTML is a fragment or a whole
  <html> document. }
procedure InkCopyText(const AText: string; const AHTML: string = '');

{ AHTML as a whole UTF-8 document, the form the clipboard's HTML format
  carries: a fragment is wrapped, a document's body is wrapped again. }
function InkHTMLDocument(const AHTML: string): string;

{ The text of a list box's selected items - every selected one when it is
  MultiSelect, otherwise the current one - a line each. }
function InkListSelection(AList: TCustomListBox; AText: TInkItemTextFunc): string;

implementation

uses StrUtils, Clipbrd;

function InkHTMLDocument(const AHTML: string): string;
var
  Lower, Body: string;
  P, E: integer;
begin
  Body := AHTML;
  Lower := LowerCase(AHTML);
  P := Pos('<body', Lower);
  if P > 0 then
  begin
    P := PosEx('>', Lower, P);
    E := RPos('</body>', Lower);
    if (P > 0) and (E > P) then Body := Copy(AHTML, P + 1, E - P - 1);
  end;
  { without the charset, a word processor reads UTF-8 as Latin-1 }
  Result := '<html><head><meta charset="utf-8"></head><body>' + Body + '</body></html>';
end;

procedure InkCopyText(const AText: string; const AHTML: string);
{$if defined(LCLCocoa) or (defined(WINDOWS) and (defined(LCLQt5) or defined(LCLQt6)))}
var
  Stream: TStringStream;
{$endif}
begin
  Clipboard.Open;
  try
    Clipboard.AsText := AText;
    if AHTML <> '' then
    begin
      {$if defined(LCLCocoa) or (defined(WINDOWS) and (defined(LCLQt5) or defined(LCLQt6)))}
      { Cocoa takes the pasteboard's own name for HTML.  Qt on Windows
        writes the header of byte offsets itself, from text/html. }
      Stream := TStringStream.Create(InkHTMLDocument(AHTML));
      try
        Clipboard.AddFormat(RegisterClipboardFormat({$ifdef LCLCocoa}'public.html'{$else}'text/html'{$endif}), Stream);
      finally
        Stream.Free
      end;
      {$else}
      { "HTML Format" with its header on Windows, text/html elsewhere }
      Clipboard.SetAsHtml(InkHTMLDocument(AHTML));
      {$endif}
    end;
  finally
    Clipboard.Close
  end;
end;

function InkListSelection(AList: TCustomListBox; AText: TInkItemTextFunc): string;
var
  I: integer;
  Lines: TStringList;
begin
  Result := '';
  Lines := TStringList.Create;
  try
    if AList.MultiSelect then
    begin
      for I := 0 to AList.Items.Count - 1 do
        if AList.Selected[I] then Lines.Add(AText(I));
    end
    else if (AList.ItemIndex >= 0) and (AList.ItemIndex < AList.Items.Count) then
      Lines.Add(AText(AList.ItemIndex));
    for I := 0 to Lines.Count - 1 do
    begin
      if I > 0 then Result := Result + LineEnding;
      Result := Result + Lines[I];
    end;
  finally
    Lines.Free
  end;
end;

constructor TInkCopyMenu.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMenu := TPopupMenu.Create(Self);
end;

function TInkCopyMenu.Add(const ACaption: string; AHandler: TNotifyEvent): TMenuItem;
begin
  Result := TMenuItem.Create(FMenu);
  Result.Caption := ACaption;
  Result.OnClick := AHandler;
  FMenu.Items.Add(Result);
end;

procedure TInkCopyMenu.Build(ASender: TObject; const ATexts: TInkCopyTexts; X, Y: integer; AOnMenu: TInkCopyMenuEvent);
var
  Item: TMenuItem;
begin
  FTexts := ATexts;
  FMenu.Items.Clear;
  if ATexts.CanSelect or (ATexts.Selection <> '') then
  begin
    Item := Add(SInkCopy, @CopySelection);
    Item.Enabled := ATexts.Selection <> '';
  end;
  if ATexts.Link <> '' then Add(SInkCopyLink, @CopyLink);
  if ATexts.Block <> '' then
  begin
    if ATexts.BlockCaption <> '' then Add(ATexts.BlockCaption, @CopyBlock)
    else
      Add(SInkCopyParagraph, @CopyBlock);
  end;
  if ATexts.All <> '' then Add(SInkCopyAll, @CopyAll);
  if Assigned(ATexts.SelectAll) then
  begin
    FMenu.Items.AddSeparator;
    Add(SInkSelectAll, @SelectAll);
  end;
  if Assigned(AOnMenu) then AOnMenu(ASender, FMenu, X, Y);
end;

procedure TInkCopyMenu.Show(AControl: TControl; const ATexts: TInkCopyTexts; X, Y: integer; AOnMenu: TInkCopyMenuEvent);
var
  P: TPoint;
begin
  Build(AControl, ATexts, X, Y, AOnMenu);
  if FMenu.Items.Count = 0 then Exit;
  P := AControl.ClientToScreen(Point(X, Y));
  FMenu.PopUp(P.X, P.Y);
end;

procedure TInkCopyMenu.CopySelection(Sender: TObject);
begin
  InkCopyText(FTexts.Selection, FTexts.SelectionHTML);
end;

procedure TInkCopyMenu.CopyBlock(Sender: TObject);
begin
  InkCopyText(FTexts.Block);
end;

procedure TInkCopyMenu.CopyLink(Sender: TObject);
begin
  InkCopyText(FTexts.Link);
end;

procedure TInkCopyMenu.CopyAll(Sender: TObject);
begin
  InkCopyText(FTexts.All);
end;

procedure TInkCopyMenu.SelectAll(Sender: TObject);
begin
  if Assigned(FTexts.SelectAll) then FTexts.SelectAll(Owner);
end;

end.
