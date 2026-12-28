{ GIF playback with a decoder of its own: it keeps the code table at 4096
  entries and stops at damaged data, where the one in FPC goes on writing
  into a full table and can crash. 0BSD. }
unit InkGIF;
{$mode objfpc}{$H+}
interface

uses Classes, SysUtils, Graphics, Types;

type
  TInkGIF = class
  private
  type TFrame = record
      X, Y, W, H, Delay, Disposal, Transparent: integer;
      Interlaced: boolean;
      PalettePos, PaletteCount: integer;   { in FData, local or global }
      CodeSize, DataPos: integer;          { LZW minimum code size; first sub-block }
    end;
  private
    FData: rawbytestring;
    FFrames: array of TFrame;
    FWidth, FHeight: integer;
    FPixels, FPrevious: array of longword;   { the screen, as B, G, R, alpha }
    FBitmap: TBitmap;
    FIndex: integer;
    FDue: QWord;
    procedure DrawFrame;
    procedure Decode(const F: TFrame; var Indexes: TBytes);
    procedure FillRect(X, Y, W, H: integer);
    procedure Publish;
  public
    constructor Create(Stream: TStream);
    destructor Destroy; override;
    function Advance: boolean;
    { the next frame waits at least Ms from now: the one who paints it
      gives its own time, so a big picture cannot take all of it }
    procedure Postpone(Ms: QWord);
    function FrameCount: integer;
    property Bitmap: TBitmap read FBitmap;
  end;

implementation

uses Math, GraphType;

const
  MostCodes = 4096;

const
  Clear = 0;   { a pixel nothing was drawn on, or a transparent one: see-through }

function PixelOf(R, G, B: byte): longword; inline;
begin
  Result := $FF000000 or (longword(R) shl 16) or (longword(G) shl 8) or B;
end;

constructor TInkGIF.Create(Stream: TStream);
var
  P, N, GlobalPos, GlobalCount, LocalCount, Delay, Disposal, Transparent, Flags: integer;

  function ByteAt(A: integer): byte;
  begin
    if (A < 1) or (A > Length(FData)) then raise EReadError.Create('Truncated GIF');
    Result := Ord(FData[A]);
  end;

  function WordAt(A: integer): integer;
  begin
    Result := ByteAt(A) + ByteAt(A + 1) * 256;
  end;

  procedure SkipBlocks;
  var
    Count: integer;
  begin
    repeat
      Count := ByteAt(P);
      Inc(P, Count + 1)
    until Count = 0;
  end;

begin
  inherited Create;
  FBitmap := TBitmap.Create;
  Stream.Position := 0;
  SetLength(FData, Stream.Size);
  if Length(FData) > 0 then Stream.ReadBuffer(FData[1], Length(FData));
  if (Copy(FData, 1, 6) <> 'GIF89a') and (Copy(FData, 1, 6) <> 'GIF87a') then raise EReadError.Create('Not a GIF');
  FWidth := WordAt(7);
  FHeight := WordAt(9);
  if (FWidth = 0) or (FHeight = 0) or (int64(FWidth) * FHeight > 64 * 1024 * 1024) then
    raise EReadError.Create('GIF size out of range');
  GlobalPos := 0;
  GlobalCount := 0;
  if ByteAt(11) and $80 <> 0 then
  begin
    GlobalPos := 14;
    GlobalCount := 1 shl ((ByteAt(11) and 7) + 1);
  end;
  P := 14 + 3 * GlobalCount;
  { what is transparent shows the page under it, as in a browser, which
    passes over the background color the file names }
  Delay := 100;
  Disposal := 0;
  Transparent := -1;
  while P <= Length(FData) do
  begin
    case ByteAt(P) of
      $3B: Break;
      $21:
      begin
        if ByteAt(P + 1) = $F9 then
        begin
          Flags := ByteAt(P + 3);
          Disposal := (Flags shr 2) and 7;
          Delay := Max(20, WordAt(P + 4) * 10);
          if Flags and 1 <> 0 then Transparent := ByteAt(P + 6)
          else
            Transparent := -1;
        end;
        Inc(P, 2);
        SkipBlocks;
      end;
      $2C:
      begin
        N := Length(FFrames);
        SetLength(FFrames, N + 1);
        FFrames[N].X := WordAt(P + 1);
        FFrames[N].Y := WordAt(P + 3);
        FFrames[N].W := WordAt(P + 5);
        FFrames[N].H := WordAt(P + 7);
        Flags := ByteAt(P + 9);
        FFrames[N].Interlaced := Flags and $40 <> 0;
        Inc(P, 10);
        if Flags and $80 <> 0 then
        begin
          LocalCount := 1 shl ((Flags and 7) + 1);
          FFrames[N].PalettePos := P;
          FFrames[N].PaletteCount := LocalCount;
          Inc(P, 3 * LocalCount);
        end
        else
        begin
          FFrames[N].PalettePos := GlobalPos;
          FFrames[N].PaletteCount := GlobalCount;
        end;
        FFrames[N].CodeSize := ByteAt(P);
        Inc(P);
        FFrames[N].DataPos := P;
        SkipBlocks;
        FFrames[N].Delay := Delay;
        FFrames[N].Disposal := Disposal;
        FFrames[N].Transparent := Transparent;
        Delay := 100;
        Disposal := 0;
        Transparent := -1;
      end;
      else
        { a file cut short or with junk at its end: the frames so far play }
        Break;
    end;
  end;
  if Length(FFrames) = 0 then raise EReadError.Create('GIF has no frames');
  SetLength(FPixels, FWidth * FHeight);
  FillRect(0, 0, FWidth, FHeight);
  FIndex := 0;
  DrawFrame;
end;

destructor TInkGIF.Destroy;
begin
  FBitmap.Free;
  inherited;
end;

procedure TInkGIF.FillRect(X, Y, W, H: integer);
var
  Row, Col: integer;
begin
  for Row := Max(0, Y) to Min(FHeight, Y + H) - 1 do
    for Col := Max(0, X) to Min(FWidth, X + W) - 1 do
      FPixels[Row * FWidth + Col] := Clear;
end;

{ LZW codes to color indexes. Codes always point back to smaller ones, the
  table stops growing at 4096, and data that breaks the rules ends the
  frame where it is: no loop can go on, no write goes past the end. }
procedure TInkGIF.Decode(const F: TFrame; var Indexes: TBytes);
var
  Prefix: array[0..MostCodes - 1] of word;
  Suffix: array[0..MostCodes - 1] of byte;
  Stack: array[0..MostCodes] of byte;
  MinSize, Size, ClearCode, EndCode, NextCode, Code, InCode, OldCode, First, SP, Done, Total: integer;
  Pos, BlockLeft, Bits: integer;
  Acc: longword;

  function ReadCode: integer;
  begin
    while Bits < Size do
    begin
      if BlockLeft = 0 then
      begin
        if Pos > Length(FData) then Exit(-1);
        BlockLeft := Ord(FData[Pos]);
        Inc(Pos);
        if BlockLeft = 0 then Exit(-1);
      end;
      if Pos > Length(FData) then Exit(-1);
      Acc := Acc or (longword(Ord(FData[Pos])) shl Bits);
      Inc(Pos);
      Dec(BlockLeft);
      Inc(Bits, 8);
    end;
    Result := Acc and ((1 shl Size) - 1);
    Acc := Acc shr Size;
    Dec(Bits, Size);
  end;

begin
  Total := F.W * F.H;
  SetLength(Indexes, Total);
  if Total = 0 then Exit;
  FillChar(Indexes[0], Total, 0);
  MinSize := F.CodeSize;
  if (MinSize < 2) or (MinSize > 8) then Exit;
  ClearCode := 1 shl MinSize;
  EndCode := ClearCode + 1;
  Size := MinSize + 1;
  NextCode := ClearCode + 2;
  OldCode := -1;
  First := 0;
  Pos := F.DataPos;
  BlockLeft := 0;
  Bits := 0;
  Acc := 0;
  Done := 0;
  while Done < Total do
  begin
    Code := ReadCode;
    if (Code < 0) or (Code = EndCode) then Break;
    if Code = ClearCode then
    begin
      Size := MinSize + 1;
      NextCode := ClearCode + 2;
      OldCode := -1;
      Continue;
    end;
    if OldCode < 0 then
    begin
      if Code >= ClearCode then Break;
      Indexes[Done] := Code;
      Inc(Done);
      First := Code;
      OldCode := Code;
      Continue;
    end;
    if Code > NextCode then Break;
    InCode := Code;
    SP := 0;
    if Code = NextCode then
    begin
      if NextCode >= MostCodes then Break;
      Stack[SP] := First;
      Inc(SP);
      Code := OldCode;
    end;
    while Code > EndCode do
    begin
      if SP >= MostCodes then Exit;
      Stack[SP] := Suffix[Code];
      Inc(SP);
      Code := Prefix[Code];
    end;
    if Code >= ClearCode then Break;
    First := Code;
    Stack[SP] := First;
    Inc(SP);
    { a full table is kept as it is until the next clear code }
    if NextCode < MostCodes then
    begin
      Prefix[NextCode] := OldCode;
      Suffix[NextCode] := First;
      Inc(NextCode);
      if (NextCode = 1 shl Size) and (Size < 12) then Inc(Size);
    end;
    OldCode := InCode;
    while (SP > 0) and (Done < Total) do
    begin
      Dec(SP);
      Indexes[Done] := Stack[SP];
      Inc(Done);
    end;
  end;
end;

procedure TInkGIF.DrawFrame;
const
  PassStart: array[0..3] of integer = (0, 4, 2, 1);
  PassStep: array[0..3] of integer = (8, 8, 4, 2);
var
  F: TFrame;
  Indexes: TBytes;
  Rows: array of integer;
  Colors: array[0..255] of longword;
  Start: QWord;
  I, Row, Col, Line, Pass, Target, V, At: integer;
begin
  Start := GetTickCount64;
  F := FFrames[FIndex];
  if F.Disposal = 3 then FPrevious := Copy(FPixels);
  for I := 0 to 255 do
    if (I < F.PaletteCount) and (F.PalettePos + 3 * I + 2 <= Length(FData)) then
    begin
      At := F.PalettePos + 3 * I;
      Colors[I] := PixelOf(Ord(FData[At]), Ord(FData[At + 1]), Ord(FData[At + 2]));
    end
    else
      Colors[I] := PixelOf(0, 0, 0);   { past the palette: black, as browsers show it }
  Indexes := nil;
  Decode(F, Indexes);
  { interlaced rows come as 0, 8, 16..., then 4, 12..., then 2, 6..., then 1, 3... }
  SetLength(Rows, F.H);
  if F.Interlaced then
  begin
    I := 0;
    for Pass := 0 to 3 do
    begin
      Line := PassStart[Pass];
      while (Line < F.H) and (I < F.H) do
      begin
        Rows[I] := Line;
        Inc(I);
        Inc(Line, PassStep[Pass]);
      end;
    end;
  end
  else
    for I := 0 to F.H - 1 do
      Rows[I] := I;
  for Row := 0 to F.H - 1 do
  begin
    Target := F.Y + Rows[Row];
    if (Target < 0) or (Target >= FHeight) then Continue;
    for Col := 0 to F.W - 1 do
    begin
      if F.X + Col >= FWidth then Break;
      V := Indexes[Row * F.W + Col];
      if V <> F.Transparent then FPixels[Target * FWidth + F.X + Col] := Colors[V];
    end;
  end;
  Publish;
  { a frame that takes longer to read than to show slows the picture down,
    so the program keeps time for everything else }
  FDue := GetTickCount64 + Max(QWord(F.Delay), 3 * (GetTickCount64 - Start));
end;

procedure TInkGIF.Publish;
var
  Raw: TRawImage;
begin
  Raw.Init;
  Raw.Description.Init_BPP32_B8G8R8A8_BIO_TTB(FWidth, FHeight);
  Raw.CreateData(False);
  Move(FPixels[0], Raw.Data^, Min(Raw.DataSize, PtrUInt(Length(FPixels)) * 4));
  FBitmap.LoadFromRawImage(Raw, True);
end;

procedure TInkGIF.Postpone(Ms: QWord);
begin
  FDue := Max(FDue, GetTickCount64 + Ms);
end;

function TInkGIF.Advance: boolean;
var
  F: TFrame;
begin
  Result := (Length(FFrames) > 1) and (GetTickCount64 >= FDue);
  if not Result then Exit;
  F := FFrames[FIndex];
  if F.Disposal = 2 then FillRect(F.X, F.Y, F.W, F.H)
  else if (F.Disposal = 3) and (Length(FPrevious) = Length(FPixels)) then FPixels := Copy(FPrevious);
  FIndex := (FIndex + 1) mod Length(FFrames);
  if FIndex = 0 then FillRect(0, 0, FWidth, FHeight);
  DrawFrame;
end;

function TInkGIF.FrameCount: integer;
begin
  Result := Length(FFrames);
end;

end.
