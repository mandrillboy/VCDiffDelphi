unit VCDiff.Shared.CodeTable;

interface
uses
  System.Classes, System.SysUtils, VCDiff.Shared.IByteBuffer, VCDiff.Shared.ByteBuffer,
  VCDiff.Includes.Include;

type
  TCodeTable = class
  private
    class var FDefaultTable: TCodeTable;
    class constructor Create;
    class destructor Destroy;
  public
    // Default CodeTable as described in the RFC doc
    const kNoOpcode: Integer = $100;
    const kCodeTableSize: Integer = 256;
  public
    inst1, inst2, size1, size2, mode1, mode2: TBytes;
  public
    const N = Byte(TVCDiffInstructionType.NOOP);
    const A = Byte(TVCDiffInstructionType.ADD);
    const R = Byte(TVCDiffInstructionType.RUN);
    const C = Byte(TVCDiffInstructionType.COPY);
    const ERR = Byte(TVCDiffInstructionType.ERROR);
    const EOD = Byte(TVCDiffInstructionType.ENDOFDATA);

    constructor Create; virtual;

    class function DefaultTable: TCodeTable; static;
    function SetBytes(const ABuffer: TBytes): Boolean;
    function GetBytes: IByteBuffer;

    class function Validate(const AMaxMode: Byte): Boolean; static;
    class function ValidateOpCode(const opcode: Integer; const inst, size, mode, maxMode: Byte): Boolean; static;
  end;


implementation

{ TCodeTable }

constructor TCodeTable.Create;
begin
  inst1 := [
      R,  // opcode 0
      A, A, A, A, A, A, A, A, A, A, A, A, A, A, A, A, A, A,  // opcodes 1-18
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 19-34
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 35-50
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 51-66
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 67-82
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 83-98
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 99-114
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 115-130
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 131-146
      C, C, C, C, C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 147-162
      A, A, A, A, A, A, A, A, A, A, A, A,  // opcodes 163-174
      A, A, A, A, A, A, A, A, A, A, A, A,  // opcodes 175-186
      A, A, A, A, A, A, A, A, A, A, A, A,  // opcodes 187-198
      A, A, A, A, A, A, A, A, A, A, A, A,  // opcodes 199-210
      A, A, A, A, A, A, A, A, A, A, A, A,  // opcodes 211-222
      A, A, A, A, A, A, A, A, A, A, A, A,  // opcodes 223-234
      A, A, A, A,  // opcodes 235-238
      A, A, A, A,  // opcodes 239-242
      A, A, A, A,  // opcodes 243-246
      C, C, C, C, C, C, C, C, C  // opcodes 247-255
  ];

  inst2 := [
    N,  // opcode 0
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 1-18
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 19-34
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 35-50
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 51-66
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 67-82
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 83-98
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 99-114
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 115-130
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 131-146
    N, N, N, N, N, N, N, N, N, N, N, N, N, N, N, N,  // opcodes 147-162
    C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 163-174
    C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 175-186
    C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 187-198
    C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 199-210
    C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 211-222
    C, C, C, C, C, C, C, C, C, C, C, C,  // opcodes 223-234
    C, C, C, C,  // opcodes 235-238
    C, C, C, C,  // opcodes 239-242
    C, C, C, C,  // opcodes 243-246
    A, A, A, A, A, A, A, A, A  // opcodes 247-255
];

  size1 := [
    0,  // opcode 0
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17,  // 1-18
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 19-34
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 35-50
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 51-66
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 67-82
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 83-98
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 99-114
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 115-130
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 131-146
    0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,  // 147-162
    1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4,  // opcodes 163-174
    1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4,  // opcodes 175-186
    1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4,  // opcodes 187-198
    1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4,  // opcodes 199-210
    1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4,  // opcodes 211-222
    1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4,  // opcodes 223-234
    1, 2, 3, 4,  // opcodes 235-238
    1, 2, 3, 4,  // opcodes 239-242
    1, 2, 3, 4,  // opcodes 243-246
    4, 4, 4, 4, 4, 4, 4, 4, 4  // opcodes 247-255
];

  size2 := [
      0,  // opcode 0
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 1-18
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 19-34
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 35-50
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 51-66
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 67-82
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 83-98
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 99-114
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 115-130
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 131-146
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 147-162
      4, 5, 6, 4, 5, 6, 4, 5, 6, 4, 5, 6,  // opcodes 163-174
      4, 5, 6, 4, 5, 6, 4, 5, 6, 4, 5, 6,  // opcodes 175-186
      4, 5, 6, 4, 5, 6, 4, 5, 6, 4, 5, 6,  // opcodes 187-198
      4, 5, 6, 4, 5, 6, 4, 5, 6, 4, 5, 6,  // opcodes 199-210
      4, 5, 6, 4, 5, 6, 4, 5, 6, 4, 5, 6,  // opcodes 211-222
      4, 5, 6, 4, 5, 6, 4, 5, 6, 4, 5, 6,  // opcodes 223-234
      4, 4, 4, 4,  // opcodes 235-238
      4, 4, 4, 4,  // opcodes 239-242
      4, 4, 4, 4,  // opcodes 243-246
      1, 1, 1, 1, 1, 1, 1, 1, 1  // opcodes 247-255
  ];

  mode1 := [
    0,  // opcode 0
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 1-18
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 19-34
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,  // opcodes 35-50
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,  // opcodes 51-66
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,  // opcodes 67-82
    4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,  // opcodes 83-98
    5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5,  // opcodes 99-114
    6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6,  // opcodes 115-130
    7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7,  // opcodes 131-146
    8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8,  // opcodes 147-162
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 163-174
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 175-186
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 187-198
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 199-210
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 211-222
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 223-234
    0, 0, 0, 0,  // opcodes 235-238
    0, 0, 0, 0,  // opcodes 239-242
    0, 0, 0, 0,  // opcodes 243-246
    0, 1, 2, 3, 4, 5, 6, 7, 8  // opcodes 247-255
  ];

  mode2 := [
    0,  // opcode 0
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 1-18
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 19-34
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 35-50
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 51-66
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 67-82
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 83-98
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 99-114
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 115-130
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 131-146
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 147-162
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,  // opcodes 163-174
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,  // opcodes 175-186
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,  // opcodes 187-198
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,  // opcodes 199-210
    4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,  // opcodes 211-222
    5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5,  // opcodes 223-234
    6, 6, 6, 6,  // opcodes 235-238
    7, 7, 7, 7,  // opcodes 239-242
    8, 8, 8, 8,  // opcodes 243-246
    0, 0, 0, 0, 0, 0, 0, 0, 0  // opcodes 247-255
  ];
end;

class constructor TCodeTable.Create;
begin
  FDefaultTable := nil;
end;

class function TCodeTable.DefaultTable: TCodeTable;
begin
  if (FDefaultTable = nil) then
    FDefaultTable := TCodeTable.Create;

  Result := FDefaultTable;
end;

class destructor TCodeTable.Destroy;
begin
  FreeAndNil(FDefaultTable);
end;

function TCodeTable.GetBytes: IByteBuffer;
var
  Buf: TBytes;
  LenInst1, LenInst2, LenSize1, LenSize2, LenMode1, LenMode2, Offset: Integer;
begin
  LenInst1 := Length(inst1);
  LenInst2 := Length(inst2);
  LenSize1 := Length(size1);
  LenSize2 := Length(size2);
  LenMode1 := Length(mode1);
  LenMode2 := Length(mode2);

  SetLength(Buf, LenInst1 + LenInst2 + LenSize1 + LenSize2 + LenMode1 + LenMode2);

  for var i := 0 to LenInst1-1 do
    Buf[i] := inst1[i];
  Offset := LenInst1;

  for var i := 0 to LenInst2-1 do
    Buf[Offset + i] := inst2[i];
  Offset := Offset + LenInst2;

  for var i := 0 to LenSize1-1 do
    Buf[Offset + i] := size1[i];
  Offset := Offset + LenSize1;

  for var i := 0 to LenSize2-1 do
    Buf[Offset + i] := size2[i];
  Offset := Offset + LenSize2;

  for var i := 0 to LenMode1-1 do
    Buf[Offset + i] := mode1[i];
  Offset := Offset + LenMode1;

  for var i := 0 to LenMode2-1 do
    Buf[Offset + i] := mode2[i];

  Result := TByteBuffer(Buf);
end;

function TCodeTable.SetBytes(const ABuffer: TBytes): Boolean;
var
  Offset: Integer;
begin
  if Length(ABuffer) <> 256 * 6 then
  begin
    Result := False;
    Exit;
  end;

  Offset := 0;
  for var i := 0 to 255 do
    inst1[i] := ABuffer[Offset + i];

  Offset := Offset + 256;
  for var i := 0 to 255 do
    inst2[i] := ABuffer[Offset + i];

  Offset := Offset + 256;
  for var i := 0 to 255 do
    size1[i] := ABuffer[Offset + i];

  Offset := Offset + 256;
  for var i := 0 to 255 do
    size2[i] := ABuffer[Offset + i];

  Offset := Offset + 256;
  for var i := 0 to 255 do
    mode1[i] := ABuffer[Offset + i];

  Offset := Offset + 256;
  for var i := 0 to 255 do
    mode2[i] := ABuffer[Offset + i];

  Result := True;
end;

class function TCodeTable.Validate(const AMaxMode: Byte): Boolean;
begin
  Result := True;
end;

class function TCodeTable.ValidateOpCode(const opcode: Integer; const inst, size, mode, maxMode: Byte): Boolean;
begin
  Result := True;
end;

end.
