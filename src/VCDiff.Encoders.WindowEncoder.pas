unit VCDiff.Encoders.WindowEncoder;

interface
uses
  System.Classes, System.SysUtils, System.Generics.Collections, VCDiff.Shared.CodeTable,
  VCDiff.Shared.AddressCache, VCDiff.Encoders.InstructionMap, VCDiff.Shared.ByteStreamWriter,
  VCDiff.Shared.VarIntBE, VCDiff.Includes.Include;

type
  TWindowEncoder = class
  private
    FInterleaved: Boolean;
    FMaxMode: Integer;
    FDictionarySize: Int64;
    FTargetLength: Int64;
    FTable: TCodeTable;
    FLastOpcodeIndex: Integer;
    FAddrCache: TAddressCache;
    FInstrMap: TInstructionMap;
    FInstructionAndSizes: TList<Byte>;
    FDataForAddAndRun: TList<Byte>;
    FAddressForCopy: TList<Byte>;
    FHasChecksum: Boolean;
    FChecksum: Cardinal;
  public
    //This is a window encoder for the VCDIFF format
    //if you are not including a checksum simply pass 0 to checksum
    //it will be ignored
    constructor Create(const ADictionarySize: Int64; const AChecksum: Cardinal; const AInterleaved: Boolean = False; const AHasChecksum: Boolean = False); virtual;
    destructor Destroy; override;
    procedure EncodeInstruction(const inst: TVCDiffInstructionType; const size: Integer; const mode: Byte = 0);
    procedure Add(const data: TBytes);
    procedure Copy(const offset, len: Integer);
    procedure Run(const size: Integer; const b: Byte);
    function CalculateLengthOfTheDeltaEncoding: Integer;

    procedure Output(const AOutputStream: TByteStreamWriter);
    property HasChecksum: Boolean read FHasChecksum;
    property IsInterleaved: Boolean read FInterleaved;
    property Checksum: Cardinal read FChecksum;
  end;


implementation

{ TWindowEncoder }

procedure TWindowEncoder.Add(const data: TBytes);
begin
  EncodeInstruction(TVCDiffInstructionType.ADD, Length(data));
  fdataForAddAndRun.AddRange(data);
  ftargetLength := ftargetLength + Length(data);
end;

function TWindowEncoder.CalculateLengthOfTheDeltaEncoding: Integer;
var
  extraLength, lengthOfDelta: Integer;
begin
  extraLength := 0;

  if (FHasChecksum) then
  begin
    extraLength := extraLength + TVarIntBE.CalcInt64Length(FChecksum);
  end;

  if (not FInterleaved) then
  begin
    lengthOfDelta := TVarIntBE.CalcInt32Length(Integer(FTargetLength)) +
                1 +
                TVarIntBE.CalcInt32Length(FDataForAddAndRun.Count) +
                TVarIntBE.CalcInt32Length(FInstructionAndSizes.Count) +
                TVarIntBE.CalcInt32Length(FAddressForCopy.Count) +
                FDataForAddAndRun.Count +
                FInstructionAndSizes.Count +
                FAddressForCopy.Count;

    lengthOfDelta := lengthOfDelta + extraLength;
    Result := lengthOfDelta;
  end
  else
  begin
    lengthOfDelta := TVarIntBE.CalcInt32Length(Integer(FTargetLength)) +
                1 +
                TVarIntBE.CalcInt32Length(0) +
                TVarIntBE.CalcInt32Length(FInstructionAndSizes.Count) +
                TVarIntBE.CalcInt32Length(0) +
                0 +
                FInstructionAndSizes.Count;

    lengthOfDelta := lengthOfDelta + extraLength;
    Result := lengthOfDelta;
  end;
end;

procedure TWindowEncoder.Copy(const offset, len: Integer);
var
  encodedAddr: Int64;
  mode: Byte;
begin
  encodedAddr := 0;
  mode := FAddrCache.EncodeAddress(offset, FDictionarySize + FTargetLength, encodedAddr);
  EncodeInstruction(TVCDiffInstructionType.COPY, len, mode);
  if (faddrCache.WriteAddressAsVarint(mode)) then
  begin
    TVarIntBE.AppendInt64(encodedAddr, faddressForCopy);
  end
  else
  begin
    faddressForCopy.Add(Byte(encodedAddr));
  end;

  ftargetLength := ftargetLength + len;
end;

constructor TWindowEncoder.Create(const ADictionarySize: Int64; const AChecksum: Cardinal; const AInterleaved, AHasChecksum: Boolean);
begin
  FChecksum := AChecksum;
  FHasChecksum := AHasChecksum;
  FInterleaved := AInterleaved;
  FDictionarySize := ADictionarySize;

  //The encoder currently doesn't support encoding with a custom table
  //will be added in later since it will be easy as decoding is already implemented
  FMaxMode := TAddressCache.DefaultLast;
  FTable := TCodeTable.DefaultTable;
  FAddrCache := TAddressCache.Create;
  FTargetLength := 0;
  FLastOpcodeIndex := -1;
  FInstrMap := TInstructionMap.Create;

  //Separate buffers for each type if not interleaved
  if (not FInterleaved) then
  begin
    FInstructionAndSizes := TList<Byte>.Create;
    FDataForAddAndRun := TList<Byte>.Create;
    FAddressForCopy := TList<Byte>.Create;
  end
  else
  begin
    FInstructionAndSizes := TList<Byte>.Create;
    FDataForAddAndRun := FInstructionAndSizes;
    FAddressForCopy := FInstructionAndSizes;
  end;
end;

destructor TWindowEncoder.Destroy;
begin
//  FTable: TCodeTable;
//  FLastOpcodeIndex: Integer;
  FAddrCache.Free;
  FInstrMap.Free;
  if (FInstructionAndSizes <> FDataForAddAndRun) then FDataForAddAndRun.Free;
  if (FInstructionAndSizes <> FAddressForCopy) then FAddressForCopy.Free;
  FInstructionAndSizes.Free;
  inherited;
end;

procedure TWindowEncoder.EncodeInstruction(const inst: TVCDiffInstructionType; const size: Integer; const mode: Byte);
var
  lastOp, compoundOp, opcode: Integer;
begin
  if (FLastOpcodeIndex >= 0) then
  begin
    lastOp := FInstructionAndSizes[FLastOpcodeIndex];

    if (inst = TVCDiffInstructionType.ADD) and (FTable.inst1[lastOp] = TCodeTable.A) then
    begin
      //warning adding two in a row
      //?? OutputDebugString('Warning: performing two ADD instructions in a row.');
    end;

//    compoundOp := TCodeTable.kNoOpcode;
    if (size <= Byte.MaxValue) then
    begin
      compoundOp := FInstrMap.LookSecondOpcode(Byte(lastOp), Byte(inst), Byte(size), mode);
      if (compoundOp <> TCodeTable.kNoOpcode) then
      begin
        FInstructionAndSizes[FLastOpcodeIndex] := Byte(compoundOp);
        FLastOpcodeIndex := -1;
        Exit;
      end;
    end;

    compoundOp := FInstrMap.LookSecondOpcode(Byte(lastOp), Byte(inst), 0, mode);
    if (compoundOp <> TCodeTable.kNoOpcode) then
    begin
      FInstructionAndSizes[FLastOpcodeIndex] := Byte(compoundOp);
      //append size to instructionAndSizes
      TVarIntBE.AppendInt32(size, FInstructionAndSizes);
      FLastOpcodeIndex := -1;
    end;
  end;

//  opcode := TCodeTable.kNoOpcode;
  if (size <= Byte.MaxValue) then
  begin
    opcode := FInstrMap.LookFirstOpcode(Byte(inst), Byte(size), mode);

    if (opcode <> TCodeTable.kNoOpcode) then
    begin
      FInstructionAndSizes.Add(Byte(opcode));
      FLastOpcodeIndex := FInstructionAndSizes.Count - 1;
      Exit;
    end;
  end;

  opcode := FInstrMap.LookFirstOpcode(Byte(inst), 0, mode);
  if (opcode = TCodeTable.kNoOpcode) then Exit;

  FInstructionAndSizes.Add(Byte(opcode));
  FLastOpcodeIndex := FInstructionAndSizes.Count - 1;
  TVarIntBE.AppendInt32(size, FInstructionAndSizes);
end;

procedure TWindowEncoder.Output(const AOutputStream: TByteStreamWriter);
var
  LengthOfDelta{, WindowSize}: Integer;
  SizeBeforeDelta, SizeAfterDelta: Int64;
begin
  LengthOfDelta := CalculateLengthOfTheDeltaEncoding;
//  WindowSize := LengthOfDelta +
//            1 +
//            TVarIntBE.CalcInt32Length(Integer(FDictionarySize)) +
//            TVarIntBE.CalcInt32Length(0);
//            TVarIntBE.CalcInt32Length(LengthOfDelta);

  //Google's Checksum Implementation Support
  if (FHasChecksum) then
  begin
    AOutputStream.writeByte(Byte(TVCDiffWindowFlags.VCDSOURCE) or Byte(TVCDiffWindowFlags.VCDCHECKSUM)); //win indicator
  end
  else
  begin
    AOutputStream.writeByte(Byte(TVCDiffWindowFlags.VCDSOURCE)); //win indicator
  end;

  TVarIntBE.AppendInt32(Integer(FDictionarySize), AOutputStream); //dictionary size
  TVarIntBE.AppendInt32(0, AOutputStream); //dictionary start position 0 is default aka encompass the whole dictionary

  TVarIntBE.AppendInt32(LengthOfDelta, AOutputStream); //length of delta

  //begin of delta encoding
  SizeBeforeDelta := AOutputStream.Position;
  TVarIntBE.AppendInt32(Integer(FTargetLength), AOutputStream); //final target length after decoding
  AOutputStream.writeByte($00); //uncompressed

  // [Here is where a secondary compressor would be used
  //  if the encoder and decoder supported that feature.]

  //non interleaved then it is separata areas for each type
  if (not FInterleaved) then
  begin
    TVarIntBE.AppendInt32(FDataForAddAndRun.Count, AOutputStream); //length of add/run
    TVarIntBE.AppendInt32(FInstructionAndSizes.Count, AOutputStream); //length of instructions and sizes
    TVarIntBE.AppendInt32(FAddressForCopy.Count, AOutputStream); //length of addresses for copys

    //Google Checksum Support
    if (FhasChecksum) then
    begin
      TVarIntBE.AppendInt64(FChecksum, AOutputStream);
    end;

    AOutputStream.writeBytes(FDataForAddAndRun.ToArray); //data section for adds and runs
    AOutputStream.writeBytes(FInstructionAndSizes.ToArray); //data for instructions and sizes
    AOutputStream.writeBytes(FAddressForCopy.ToArray); //data for addresses section copys
  end
  else
  begin
    //interleaved everything is woven in and out in one block
    TVarIntBE.AppendInt32(0, AOutputStream); //length of add/run
    TVarIntBE.AppendInt32(FInstructionAndSizes.Count, AOutputStream); //length of instructions and sizes + other data for interleaved
    TVarIntBE.AppendInt32(0, AOutputStream); //length of addresses for copys

    //Google Checksum Support
    if (FhasChecksum) then
    begin
      TVarIntBE.AppendInt64(checksum, AOutputStream);
    end;

    AOutputStream.WriteBytes(FInstructionAndSizes.ToArray); //data for instructions and sizes, in interleaved it is everything
  end;
  //end of delta encoding

  SizeAfterDelta := AOutputStream.Position;
  if (LengthOfDelta <> SizeAfterDelta - SizeBeforeDelta) then
  begin
    //Console.WriteLine("Delta output length does not match");
  end;

  FDataForAddAndRun.Clear;
  FInstructionAndSizes.Clear;
  FAddressForCopy.Clear;

  if (FTargetLength = 0) then
  begin
    //Console.WriteLine("Empty target window");
  end;

  FreeAndNil(FAddrCache);
  FAddrCache := TAddressCache.Create;
end;

procedure TWindowEncoder.Run(const size: Integer; const b: Byte);
begin
  EncodeInstruction(TVCDiffInstructionType.RUN, size);
  FDataForAddAndRun.Add(b);
  FTargetLength := FTargetLength + size;
end;

end.
