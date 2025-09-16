unit VCDiff.Decoders.InstructionDecoder;

interface
uses
  System.Types, VCDiff.Shared.CodeTable, VCDiff.Shared.ByteBuffer, VCDiff.Includes.Include,
  VCDiff.Decoders.CustomCodeTableDecoder;

type
  TInstructionDecoder = class
  private
    FTable: TCodeTable;
    FSource: TByteBuffer;
    FPendingSecond: Integer;
  public
    /// <summary>
    /// Decodes the incoming instruction from the buffer
    /// </summary>
    /// <param name="AInputStream">the instruction buffer</param>
    /// <param name="ACustomTable">custom code table if any. Default is null.</param>
    constructor Create(const AInputStream: TByteBuffer; const ACustomTable: TCustomCodeTableDecoder = nil); virtual;
    /// <summary>
    /// Gets the next instruction from the buffer
    /// </summary>
    /// <param name="size">the size</param>
    /// <param name="mode">the mode</param>
    /// <returns></returns>
    function Next(var ASize: Integer; var AMode: Byte): TVCDiffInstructionType;
  end;

implementation
uses
  VCDiff.Shared.VarIntBE;

{ TInstructionDecoder }

constructor TInstructionDecoder.Create(const AInputStream: TByteBuffer; const ACustomTable: TCustomCodeTableDecoder);
begin
  if (ACustomTable <> nil) then
    FTable := ACustomTable.CustomTable
  else
    FTable := TCodeTable.DefaultTable;

  FSource := AInputStream;
  FPendingSecond := TCodeTable.kNoOpcode;
end;

function TInstructionDecoder.Next(var ASize: Integer; var AMode: Byte): TVCDiffInstructionType;
var
  OpCode, InstructionType, InstructionMode: Byte;
  InstructionSize, Start: Integer;
begin
//  OpCode := 0;
//  InstructionType := TCodeTable.N;
//  InstructionSize := 0;
//  InstructionMode := 0;
  Start := Integer(FSource.Position);

  while (True) do
  begin
    if (FPendingSecond <> TCodeTable.kNoOpcode) then
    begin
      OpCode := Byte(FPendingSecond);
      FPendingSecond := TCodeTable.kNoOpcode;
      InstructionType := FTable.inst2[OpCode];
      InstructionSize := FTable.size2[OpCode];
      InstructionMode := FTable.mode2[OpCode];
      Break;
    end;

    if (not FSource.CanRead) then
    begin
      ASize := 0;
      AMode := 0;
      Result := TVCDiffInstructionType.ENDOFDATA;
      Exit;
    end;

    OpCode := FSource.PeekByte;

    if (FTable.inst2[OpCode] <> TCodeTable.N) then
    begin
      FPendingSecond := FSource.PeekByte;
    end;

    FSource.Next;
    InstructionType := FTable.inst1[OpCode];
    InstructionSize := FTable.size1[OpCode];
    InstructionMode := FTable.mode1[OpCode];

    if (InstructionType <> TCodeTable.N) then Break;
  end;

  if (InstructionSize = 0) then
  begin
    ASize := TVarIntBE.ParseInt32(FSource);
    case ASize of
      Integer(TVCDiffResult.ERRROR):
        begin
          AMode := 0;
          ASize := 0;
          Result := TVCDiffInstructionType.ERROR;
          Exit;
        end;
      Integer(TVCDiffResult.EOD):
        begin
          AMode := 0;
          ASize := 0;
          //reset it back before we read the instruction
          //otherwise when parsing interleave we will miss data
          FSource.Position := Start;
          Result := TVCDiffInstructionType.ENDOFDATA;
          Exit;
        end;
    end;
  end
  else
  begin
    ASize := InstructionSize;
  end;

  AMode := InstructionMode;
  Result := TVCDiffInstructionType(InstructionType);
end;

end.
