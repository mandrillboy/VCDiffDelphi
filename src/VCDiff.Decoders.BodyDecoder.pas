unit VCDiff.Decoders.BodyDecoder;

interface
uses
  System.Classes, System.SysUtils, System.Generics.Collections,
  VCDiff.Shared.IByteBuffer, VCDiff.Shared.ByteStreamWriter,
  VCDiff.Decoders.WindowDecoder, VCDiff.Decoders.CustomCodeTableDecoder,
  VCDiff.Includes.Include, VCDiff.Shared.ByteBuffer, VCDiff.Shared.AddressCache;

type
  TBodyDecoder = class
  private
    FWindow: TWindowDecoder;
    FOutputStream: TByteStreamWriter;
    FDict: IByteBuffer;
    FTarget: IByteBuffer;
    FAddressCache: TAddressCache;
    FDecodedOnly: Int64;
//    FBytesWritten: Int64;
    FTargetData: TList<Byte>;
    FCustomTable: TCustomCodeTableDecoder;
  public
    /// <summary>
    /// The main decoder loop for the data
    /// </summary>
    /// <param name="w">the window decoder</param>
    /// <param name="dictionary">the dictionary data</param>
    /// <param name="target">the target data</param>
    /// <param name="sout">the out stream</param>
    /// <param name="customTable">custom table if any. Default is null.</param>
    constructor Create(const AWindowDecoder: TWindowDecoder; const ADictionary, ATarget: IByteBuffer; const AOutputStream: TByteStreamWriter; const ACustomTable: TCustomCodeTableDecoder = nil); virtual;
    destructor Destroy; override;

    /// <summary>
    /// Decode if as expecting interleave
    /// </summary>
    /// <returns></returns>
    function DecodeInterleave: TVCDiffResult;

    /// <summary>
    /// Decode normally
    /// </summary>
    /// <returns></returns>
    function Decode: TVCDiffResult;
    function DecodeCopy(const ASize: Integer; const AMode: Byte; const AAddresses: TByteBuffer): TVCDiffResult;
    function DecodeRun(const ASize: Integer; const AAddRun: TByteBuffer): TVCDiffResult;
    function DecodeAdd(const ASize: Integer; const AAddRun: TByteBuffer): TVCDiffResult;

    //the total bytes decoded
    property Decoded: Int64 read FDecodedOnly;
  end;

implementation
uses
  VCDiff.Decoders.InstructionDecoder, VCDiff.Shared.Checksum;

{ TBodyDecoder }

constructor TBodyDecoder.Create(const AWindowDecoder: TWindowDecoder; const ADictionary, ATarget: IByteBuffer; const AOutputStream: TByteStreamWriter; const ACustomTable: TCustomCodeTableDecoder);
begin
  if (ACustomTable <> nil) then
  begin
    FCustomTable := ACustomTable;
    FAddressCache := TAddressCache.Create(Byte(FCustomTable.NearSize), Byte(FCustomTable.SameSize));
  end
  else
    FAddressCache := TAddressCache.Create;

  FWindow := AWindowDecoder;
  FOutputStream := AOutputStream;
  FDict := ADictionary;
  FTarget := ATarget;
  FTargetData := TList<Byte>.Create;
end;

function TBodyDecoder.Decode: TVCDiffResult;
var
  InstructionBuffer, AddressBuffer, AddRunBuffer: TByteBuffer;
  InstrDecoder: TInstructionDecoder;
  DecodedSize: Integer;
  Mode: Byte;
  Instruction: TVCDiffInstructionType;
  Adler: Cardinal;
begin
  InstructionBuffer := nil;
  AddressBuffer := nil;
  AddRunBuffer := nil;
  InstrDecoder := nil;
  try
    InstructionBuffer := TByteBuffer.Create(FWindow.InstructionsAndSizesData);
    AddressBuffer := TByteBuffer.Create(FWindow.AddressesForCopyData);
    AddRunBuffer := TByteBuffer.Create(FWindow.AddRunData);

    InstrDecoder := TInstructionDecoder.Create(InstructionBuffer, FCustomTable);

    Result := TVCDiffResult.SUCCESS;

    while (FDecodedOnly < FWindow.DecodedDeltaLength) and (InstructionBuffer.CanRead) do
    begin
      DecodedSize := 0;
      Mode := 0;

      Instruction := InstrDecoder.Next(DecodedSize, Mode);

      case Instruction of
        TVCDiffInstructionType.ENDOFDATA:
          begin
            FTargetData.Clear;
            Result := TVCDiffResult.EOD;
            Exit;
          end;
        TVCDiffInstructionType.ERROR:
          begin
            FTargetData.Clear;
            Result := TVCDiffResult.ERRROR;
            Exit;
          end;
        TVCDiffInstructionType.ADD:
          begin
            Result := DecodeAdd(DecodedSize, AddRunBuffer);
          end;
        TVCDiffInstructionType.RUN:
          begin
            Result := DecodeRun(DecodedSize, AddRunBuffer);
          end;
        TVCDiffInstructionType.COPY:
          begin
            Result := DecodeCopy(DecodedSize, Mode, AddressBuffer);
          end;
      else
        FTargetData.Clear;
        Result := TVCDiffResult.ERRROR;
        Exit;
      end;
    end;

    if (FWindow.HasChecksum) then
    begin
      Adler := TChecksum.ComputeAdler32(FTargetData.ToArray);

      if (Adler <> FWindow.Checksum) then
      begin
        Result := TVCDiffResult.ERRROR;
      end;
    end;

    FTargetData.Clear;
  finally
    InstructionBuffer.Free;
    AddressBuffer.Free;
    AddRunBuffer.Free;
    InstrDecoder.Free;
  end;
end;

function TBodyDecoder.DecodeAdd(const ASize: Integer; const AAddRun: TByteBuffer): TVCDiffResult;
var
  RBytes: TBytes;
begin
  if (AAddRun.Position + ASize > AAddRun.Size) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  if (not AAddRun.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  RBytes := AAddRun.ReadBytes(ASize);
  FOutputStream.WriteBytes(RBytes);
  FTargetData.AddRange(RBytes);
  FDecodedOnly := FDecodedOnly + ASize;
  Result := TVCDiffResult.SUCCESS;
end;

function TBodyDecoder.DecodeCopy(const ASize: Integer; const AMode: Byte; const AAddresses: TByteBuffer): TVCDiffResult;
var
  Here, Decoded: Int64;
  RBytes: TBytes;
begin
  Here := FWindow.SourceLength + FDecodedOnly;
  Decoded := FAddressCache.DecodeAddress(Here, AMode, AAddresses);

  case Decoded of
    Int64(TVCDiffResult.ERRROR):
      begin
        Result := TVCDiffResult.ERRROR;
        Exit;
      end;
    Int64(TVCDiffResult.EOD):
      begin
        Result := TVCDiffResult.EOD;
        Exit;
      end;
  else
    if (Decoded < 0) or (Decoded > Here) then
    begin
      Result := TVCDiffResult.ERRROR;
      Exit;
    end;
  end;

  if (Decoded + ASize <= FWindow.SourceLength) then
  begin
    FDict.Position := Decoded;
    RBytes := FDict.ReadBytes(ASize);
    FOutputStream.WriteBytes(RBytes);
    FTargetData.AddRange(RBytes);
    FDecodedOnly := FDecodedOnly + ASize;
    Result := TVCDiffResult.SUCCESS;
    Exit;
  end;

  Result := TVCDiffResult.ERRROR;
end;

function TBodyDecoder.DecodeInterleave: TVCDiffResult;
var
  InterleaveLength: Int64;
  Previous: TList<Byte>;
  DidBreakBeforeComplete: Boolean;
  LastDecodedSize: Integer;
  LastDecodedInstruction: TVCDiffInstructionType;
  Adler: Cardinal;
  Incoming: TByteBuffer;
  InitialLength: Int64;
  InstrDecoder: TInstructionDecoder;
  DecodedSize: Integer;
  Mode: Byte;
  Instruction: TVCDiffInstructionType;
begin
  Result := TVCDiffResult.SUCCESS;

  Previous := nil;
  try

    //since interleave expected then the last point that was most likely decoded was the lengths section
    //so following is all data for the add run copy etc
    InterleaveLength := FWindow.InstructionAndSizesLength;
    Previous := TList<Byte>.Create;
//    DidBreakBeforeComplete := False;
    LastDecodedSize := 0;
    LastDecodedInstruction := TVCDiffInstructionType.NOOP;

    while (InterleaveLength > 0) do
    begin
      if (FTarget.CanRead) then
      begin
        InstrDecoder := nil;
        Incoming := nil;
        try
          //read in
          DidBreakBeforeComplete := False;

          //try to read in all interleaved bytes
          //if not then it will buffer for next time
          Previous.AddRange(FTarget.ReadBytes(Integer(InterleaveLength)));
          Incoming := TByteBuffer.Create(Previous.ToArray);
          Previous.Clear;
          InitialLength := Incoming.Size;

          InstrDecoder := TInstructionDecoder.Create(Incoming, FCustomTable);

          while (Incoming.CanRead) and (FDecodedOnly < fwindow.DecodedDeltaLength) do
          begin
            DecodedSize := 0;
            Mode := 0;
  //          Instruction := TVCDiffInstructionType.NOOP;

            if (LastDecodedSize > 0) and (LastDecodedInstruction <> TVCDiffInstructionType.NOOP) then
            begin
              DecodedSize := LastDecodedSize;
  //            Instruction := LastDecodedInstruction;
            end
            else
            begin
              Instruction := InstrDecoder.Next(DecodedSize, Mode);

              case (Instruction) of
                TVCDiffInstructionType.ENDOFDATA:
                  DidBreakBeforeComplete := True;

                TVCDiffInstructionType.ERROR:
                  begin
                    FTargetData.Clear;
                    Result := TVCDiffResult.ERRROR;
                    Exit;
                  end;
              end;

              //if instruction is EOD then decodedSize will be 0 as well
              //the last part of the buffer containing the instruction will be
              //buffered for the next loop
              LastDecodedInstruction := Instruction;
              LastDecodedSize := DecodedSize;

              if (DidBreakBeforeComplete) then
              begin
                //we don't have all the data so store this pointer into a temporary list to resolve next loop
  //              DidBreakBeforeComplete := True;
                InterleaveLength := InterleaveLength - Incoming.Position;

                if (InitialLength - Incoming.Position > 0) then
                begin
                  Previous.AddRange(Incoming.ReadBytes(Integer(InitialLength - Incoming.Position)));
                end;

                Break;
              end;

              case Instruction of
                TVCDiffInstructionType.ADD:
                  Result := DecodeAdd(DecodedSize, Incoming);

                TVCDiffInstructionType.RUN:
                  Result := DecodeRun(DecodedSize, Incoming);

                TVCDiffInstructionType.COPY:
                  Result := DecodeCopy(DecodedSize, Mode, Incoming);
              else
                FTargetData.Clear;
                Result := TVCDiffResult.ERRROR;
                Exit;
              end;

              if (Result = TVCDiffResult.EOD) then
              begin
                //we don't have all the data so store this pointer into a temporary list to resolve next loop
  //              DidBreakBeforeComplete := True;
                InterleaveLength := InterleaveLength - Incoming.Position;

                if (InitialLength - Incoming.Position > 0) then
                begin
                  Previous.AddRange(Incoming.ReadBytes(Integer(InitialLength - Incoming.Position)));
                end;
                Break;
              end;

              //reset these as we have successfully used them
              LastDecodedInstruction := TVCDiffInstructionType.NOOP;
              LastDecodedSize := 0;
            end;

            if (not DidBreakBeforeComplete) then
            begin
              InterleaveLength := InterleaveLength - InitialLength;
            end;
          end;
        finally
          Incoming.Free;
          InstrDecoder.Free;
        end;
      end;
    end;

    if (FWindow.HasChecksum) then
    begin
      Adler := TChecksum.ComputeAdler32(FTargetData.ToArray);

      if (Adler <> FWindow.Checksum) then
      begin
        Result := TVCDiffResult.ERRROR;
      end;
    end;

    FTargetData.Clear;
  finally
    Previous.Free;
  end;
end;

function TBodyDecoder.DecodeRun(const ASize: Integer; const AAddRun: TByteBuffer): TVCDiffResult;
var
  b: Byte;
begin
  if (AAddRun.Position + 1 > AAddRun.Size) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  if (not AAddRun.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  b := AAddRun.ReadByte;

  for var i := 0 to ASize-1 do
  begin
    FOutputStream.WriteByte(b);
    FTargetData.Add(b);
  end;

  FDecodedOnly := FDecodedOnly + ASize;

  Result := TVCDiffResult.SUCCESS;
end;

destructor TBodyDecoder.Destroy;
begin
  FTargetData.Free;
  FAddressCache.Free;
  inherited;
end;

end.
