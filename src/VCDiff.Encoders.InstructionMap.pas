unit VCDiff.Encoders.InstructionMap;

interface
uses
  System.Classes, System.SysUtils, VCDiff.Shared.CodeTable, VCDiff.Includes.Include,
  VCDiff.Shared.AddressCache;

type
  TInstructionMap = class
  private type
    TOpcodeMap2 = class
    private
      FOpCodes2: TArray<TArray<TArray<Integer>>>;
      FMaxSize: Integer;
      FNumInstAndModes: Integer;
    public
      constructor Create(const ANumInstAndModes, AMaxSize: Integer); virtual;
      procedure Add(const First, Inst, Size, Mode, OpCode: Byte);
      function NewSizeOpcodeArray(const Size: Integer): TArray<Integer>;
      function LookUp(const First, Inst, Size, Mode: Byte): Integer;
    end;
  private type
    TOpcodeMap = class
    private
      FOpCodes: TArray<TArray<Integer>>;
      FMaxSize: Integer;
      FNumInstAndModes: Integer;
    public
      constructor Create(const ANumInstAndModes, AMaxSize: Integer); virtual;
      procedure Add(const Inst, Size, Mode, OpCode: Byte);
      function LookUp(const Inst, Size, Mode: Byte): Integer;
    end;
  private
    FTable: TCodeTable;
    FFirstMap: TOpcodeMap;
    FSecondMap: TOpcodeMap2;
  public
    /// <summary>
    /// Instruction mapping for op codes and such for using in encoding
    /// </summary>
    constructor Create; virtual;
    destructor Destroy; override;
    function LookFirstOpcode(const Inst, Size, Mode: Byte): Integer;
    function LookSecondOpcode(const First, Inst, Size, Mode: Byte): Integer;
    class function FindMaxSize(const Sizes: TBytes): Byte; static;
  end;

implementation

{ TInstructionMap.TOpcodeMap2 }

procedure TInstructionMap.TOpcodeMap2.Add(const First, Inst, Size, Mode, OpCode: Byte);
var
  InstMode: TArray<TArray<Integer>>;
  SizeArray: TArray<Integer>;
begin
  InstMode := FOpCodes2[First];

  if (Length(InstMode) = 0) then
  begin
    SetLength(InstMode, FNumInstAndModes);
    FOpCodes2[OpCode] := InstMode;
  end;

  SizeArray := InstMode[Inst + Mode];
  if (Length(SizeArray) = 0) then
  begin
    SizeArray := NewSizeOpcodeArray(FMaxSize + 1);
    InstMode[Inst + Mode] := SizeArray;
  end;

  if (SizeArray[Size] = TCodeTable.kNoOpcode) then
  begin
    SizeArray[Size] := OpCode;
  end;
end;

constructor TInstructionMap.TOpcodeMap2.Create(const ANumInstAndModes, AMaxSize: Integer);
begin
  FMaxSize := AMaxSize;
  FNumInstAndModes := ANumInstAndModes;
  SetLength(FOpCodes2, TCodeTable.kCodeTableSize);
end;

function TInstructionMap.TOpcodeMap2.LookUp(const First, Inst, Size, Mode: Byte): Integer;
var
  InstMode: TArray<TArray<Integer>>;
  SizeArray: TArray<Integer>;
  InstModePointer: Integer;
begin
  if (Size > FMaxSize) then
  begin
    Result := TCodeTable.kNoOpcode;
    Exit;
  end;

  InstMode := FOpCodes2[First];
  if (Length(InstMode) = 0) then
  begin
    Result := TCodeTable.kNoOpcode;
    Exit;
  end;

  if (Inst = TCodeTable.C) then
    InstModePointer := (Inst + Mode)
  else
    InstModePointer := Inst;

  SizeArray := InstMode[InstModePointer];
  if (Length(SizeArray) = 0) then
  begin
    Result := TCodeTable.kNoOpcode;
    Exit;
  end;

  Result := SizeArray[Size];
end;

function TInstructionMap.TOpcodeMap2.NewSizeOpcodeArray(const Size: Integer): TArray<Integer>;
begin
  SetLength(Result, Size);
  for var i := 0 to Size-1 do
    Result[i] := TCodeTable.kNoOpcode;
end;

{ TInstructionMap.TOpcodeMap }

procedure TInstructionMap.TOpcodeMap.Add(const Inst, Size, Mode, OpCode: Byte);
begin
  if (FOpCodes[Inst + Mode,Size] = TCodeTable.kNoOpcode) then
    FOpCodes[Inst + Mode, Size] := opcode;
end;

constructor TInstructionMap.TOpcodeMap.Create(const ANumInstAndModes, AMaxSize: Integer);
begin
  FMaxSize := AMaxSize;
  FNumInstAndModes := AnumInstAndModes;

  SetLength(Fopcodes, AnumInstAndModes);
  for var i := 0 to AnumInstAndModes-1 do
  begin
    SetLength(Fopcodes[i], AMaxSize+1);
    for var j := 0 to AMaxSize do
      Fopcodes[i,j] := TCodeTable.kNoOpcode;
  end;
end;

function TInstructionMap.TOpcodeMap.LookUp(const Inst, Size, Mode: Byte): Integer;
var
  InstMode: Integer;
begin
  if (Inst = TCodeTable.C) then
    InstMode := Inst + Mode
  else
    InstMode := Inst;

  if (Size > FMaxSize) then
  begin
    Result := TCodeTable.kNoOpcode;
    Exit;
  end;

  Result := Fopcodes[InstMode, Size];
end;

{ TInstructionMap }

constructor TInstructionMap.Create;
var
  Found: Integer;
begin
  FTable := TCodeTable.DefaultTable;
  FFirstMap := TOpcodeMap.Create(Integer(TVCDiffInstructionType.LAST) + TAddressCache.DefaultLast + 1, FindMaxSize(FTable.size1));
  FSecondMap := TOpcodeMap2.Create(Integer(TVCDiffInstructionType.LAST) + TAddressCache.DefaultLast + 1, FindMaxSize(FTable.size2));

  for var opcode := 0 to TCodeTable.kCodeTableSize do {-1 ?}
  begin
    if (FTable.inst2[opcode] = TCodeTable.N) then
    begin
      FFirstMap.Add(FTable.inst1[opcode], FTable.size1[opcode], FTable.mode1[opcode], Byte(opcode));
    end
    else
      if (FTable.inst1[opcode] = TCodeTable.N) then
      begin
        ffirstMap.Add(FTable.inst1[opcode], FTable.size1[opcode], FTable.mode1[opcode], Byte(opcode));
      end;
  end;

  for var opcode := 0 to TCodeTable.kCodeTableSize do {-1 ?}
  begin
    if ((FTable.inst1[opcode] <> TCodeTable.N) and (FTable.inst2[opcode] <> TCodeTable.N)) then
    begin
      Found := LookFirstOpcode(FTable.inst1[opcode], FTable.size1[opcode], FTable.mode1[opcode]);
      if (Found = TCodeTable.kNoOpcode) then Continue;
      fsecondMap.Add(Byte(Found), FTable.inst2[opcode], FTable.size2[opcode], FTable.mode2[opcode], Byte(opcode));
    end;
  end;
end;

destructor TInstructionMap.Destroy;
begin
  if (FTable <> TCodeTable.DefaultTable) then FTable.Free;
  FFirstMap.Free;
  FSecondMap.Free;
  inherited;
end;

class function TInstructionMap.FindMaxSize(const Sizes: TBytes): Byte;
begin
  Result := Sizes[0];
  for var i := 1 to Length(Sizes)-1 do
    if (Result < Sizes[i]) then
      Result := Sizes[i];
end;

function TInstructionMap.LookFirstOpcode(const Inst, Size, Mode: Byte): Integer;
begin
  Result := FFirstMap.LookUp(Inst, Size, Mode);
end;

function TInstructionMap.LookSecondOpcode(const first, Inst, Size, Mode: Byte): Integer;
begin
  Result := FSecondMap.LookUp(first, Inst, Size, Mode);
end;

end.
