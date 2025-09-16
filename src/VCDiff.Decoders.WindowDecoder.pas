unit VCDiff.Decoders.WindowDecoder;

interface
uses
  System.Classes, System.SysUtils, VCDiff.Shared.IByteBuffer, VCDiff.Includes.Include;

type
  TWindowDecoder = class
  public type
    TParseableChunk = class
    private
      FLimit, FPosition, FStart: Int64;
      function GetUnparsedSize: Int64;
      function GetIsEmpty: Boolean;
      function GetParsedSize: Int64;
      procedure SetPosition(const Value: Int64);
    public
      constructor Create(const S, Len: Int64);
      property UnparsedSize: Int64 read GetUnparsedSize;
      property Limit: Int64 read FLimit;
      property IsEmpty: Boolean read GetIsEmpty;
      property Start: Int64 read FStart;
      property ParsedSize: Int64 read GetParsedSize;
      property Position: Int64 read FPosition write SetPosition;
    end;
  private
    FBuffer: IByteBuffer;
    FReturnCode: Integer;
    FDeltaEncodingLength: Int64;
    FDeltaEncodingStart: Int64;
    FChunk: TParseableChunk;
    FDeltaIndicator: Byte;
    FDictionarySize: Int64;
    FWinIndicator: Byte;
    FSourceLength: Int64;
    FSourcePosition: Int64;
    FTargetLength: Int64;
    FAddRunLength: Int64;
    FInstructionAndSizesLength: Int64;
    FAddressForCopyLength: Int64;
    FChecksum: Cardinal;
    FHasChecksum: Boolean;

    FAddRun: TBytes;
    FInstructionAndSizes: TBytes;
    FAddressesForCopy: TBytes;
//    FAddressesForCopyData: TBytes;
//    FAddressesForCopyLength: Int64;
//    FInstructionsAndSizesData: TBytes;
    function GetDeltaLength: Int64;
  public
    /// <summary>
    /// Parses the window from the data
    /// </summary>
    /// <param name="dictionarySize">the dictionary size</param>
    /// <param name="buffer">the buffer containing the incoming data</param>
    constructor Create(const ADictionarySize: Int64; const ABuffer: IByteBuffer); virtual;
    destructor Destroy; override;

    /// <summary>
    /// Decodes the window header - Parses it basically
    /// </summary>
    /// <param name="googleVersion">if true will check for checksum and if interleaved</param>
    /// <returns></returns>
    function Decode(const AGoogleVersion: Boolean): Boolean;
    function ParseByte(var Value: Byte): Boolean;
    function ParseInt32(var Value: Integer): Boolean;
    function ParseUInt32(var Value: Cardinal): Boolean;
    function ParseSourceSegmentLengthAndPosition(const AFrom: Int64; var ASourceLength, ASourcePosition: Int64): Boolean;
    function ParseWindowIndicatorAndSegment(const ADictionarySize, ADecodedTargetSize: Int64; const AAllowVCDTarget: Boolean; var AWinIndicator: Byte; var ASourceSegmentLength, ASourceSegmentPosition: Int64): Boolean;
    function ParseWindowLengths(var ATargetWindowLength: Int64): Boolean;
    function ParseDeltaIndicator: Boolean;
    function ParseSectionLengths(const AHasChecksum: Boolean; var AAddRunLength, AInstructionsLength, AAddressLength: Int64; var AChecksum: Cardinal): Boolean;

    property AddRunData: TBytes read FAddRun;
    property InstructionsAndSizesData: TBytes read FInstructionAndSizes;
    property AddressesForCopyData: TBytes read FAddressesForCopy;
    property AddRunLength: Int64 read FAddRunLength;
    property InstructionAndSizesLength: Int64 read FInstructionAndSizesLength;
    property AddressesForCopyLength: Int64 read FAddressForCopyLength;
    property WinIndicator: Byte read FWinIndicator;
    property SourcePosition: Int64 read FSourcePosition;
    property SourceLength: Int64 read FSourceLength;
    property DecodedDeltaLength: Int64 read FTargetLength;
    property DeltaStart: Int64 read FDeltaEncodingStart;
    property DeltaLength: Int64 read GetDeltaLength;
    property DeltaIndicator: Byte read FDeltaIndicator;
    property Checksum: Cardinal read FChecksum;
    property HasChecksum: Boolean read FHasChecksum;
    property ReturnCode: Integer read FReturnCode;
  end;

implementation
uses
  VCDiff.Shared.VarIntBE;

{ TWindowDecoder }

constructor TWindowDecoder.Create(const ADictionarySize: Int64; const ABuffer: IByteBuffer);
begin
  FDictionarySize := ADictionarySize;
  FBuffer := ABuffer;
  FChunk := TParseableChunk.Create(FBuffer.Position, FBuffer.Size);
  FReturnCode := Integer(TVCDiffResult.SUCCESS);
end;

function TWindowDecoder.Decode(const AGoogleVersion: Boolean): Boolean;
var
  Success: Boolean;
begin
  Success := ParseWindowIndicatorAndSegment(FDictionarySize, 0, False, FWinIndicator, FSourceLength, FSourcePosition);

  if (not Success) then
  begin
    Result := False;
    Exit;
  end;

  Success := ParseWindowLengths(FTargetLength);

  if (not Success) then
  begin
    Result := False;
    Exit;
  end;

  Success := ParseDeltaIndicator;

  if (not Success) then
  begin
    Result := False;
    Exit;
  end;

  FHasChecksum := False;

  if ((WinIndicator and Integer(TVCDiffWindowFlags.VCDCHECKSUM)) <> 0) and (AGoogleVersion) then
  begin
    FHasChecksum := True;
  end;

  Success := ParseSectionLengths(HasChecksum, FAddRunLength, FInstructionAndSizesLength, FAddressForCopyLength, FChecksum);

  if (not Success) then
  begin
    Result := False;
    Exit;
  end;

  if (AGoogleVersion) and (addRunLength = 0) and (FAddressForCopyLength = 0) and (InstructionAndSizesLength > 0) then
  begin
    //interleave format
    Result := True;
    Exit;
  end;

  if (FBuffer.CanRead) then
  begin
    FAddRun := FBuffer.ReadBytes(Integer(addRunLength));
  end;

  if (FBuffer.CanRead) then
  begin
    FInstructionAndSizes := FBuffer.ReadBytes(Integer(FInstructionAndSizesLength));
  end;

  if (FBuffer.CanRead) then
  begin
    FAddressesForCopy := FBuffer.ReadBytes(Integer(FAddressForCopyLength));
  end;

  Result := True;
end;

destructor TWindowDecoder.Destroy;
begin
  FChunk.Free;
  inherited;
end;

function TWindowDecoder.GetDeltaLength: Int64;
begin
  Result := FDeltaEncodingStart + FDeltaEncodingLength;
end;

function TWindowDecoder.ParseByte(var Value: Byte): Boolean;
begin
  if (Integer(TVCDiffResult.SUCCESS) <> FReturnCode) then
  begin
    Value := 0;
    Result := False;
    Exit;
  end;

  if (FChunk.IsEmpty) then
  begin
    FReturnCode := Integer(TVCDiffResult.EOD);
    Value := 0;
    Result := False;
    Exit;
  end;

  Value := FBuffer.ReadByte;
  FChunk.Position := FBuffer.Position;
  Result := True;
end;

function TWindowDecoder.ParseDeltaIndicator: Boolean;
begin
  if (not ParseByte(FDeltaIndicator)) then
  begin
    FReturnCode := Integer(TVCDiffResult.ERRROR);
    Result := False;
    Exit;
  end;

  if ((DeltaIndicator and (Integer(TVCDiffCompressFlags.VCDDATACOMP) or Integer(TVCDiffCompressFlags.VCDINSTCOMP) or Integer(TVCDiffCompressFlags.VCDADDRCOMP))) > 0) then
  begin
    FReturnCode := Integer(TVCDiffResult.ERRROR);
    Result := False;
    Exit;
  end;

  Result := True;
end;

function TWindowDecoder.ParseInt32(var Value: Integer): Boolean;
var
  Parsed: Integer;
begin
  if (Integer(TVCDiffResult.SUCCESS) <> FReturnCode) then
  begin
    Value := 0;
    Result := False;
    Exit;
  end;

  if (FChunk.IsEmpty) then
  begin
    Value := 0;
    FReturnCode := Integer(TVCDiffResult.EOD);
    Result := False;
    Exit;
  end;

  Parsed := TVarIntBE.ParseInt32(FBuffer);
  case Parsed of
    Integer(TVCDiffResult.ERRROR),
    Integer(TVCDiffResult.EOD):
      begin
        Value := 0;
        Result := False;
        Exit;
      end;
  end;

  FChunk.Position := FBuffer.Position;
  Value := Parsed;
  Result := True;
end;

function TWindowDecoder.ParseSectionLengths(const AHasChecksum: Boolean; var AAddRunLength, AInstructionsLength, AAddressLength: Int64; var AChecksum: Cardinal): Boolean;
var
  OutAdd, OutInstruct, OutAddress: Integer;
  DeltaHeaderLength, TotalLen: Int64;
begin
  ParseInt32(OutAdd);
  ParseInt32(OutInstruct);
  ParseInt32(OutAddress);
  FChecksum := 0;

  if (FHasChecksum) then
  begin
    ParseUInt32(AChecksum);
  end;

  AAddRunLength := OutAdd;
  AAddressLength := OutAddress;
  AInstructionsLength := OutInstruct;

  if (FReturnCode <> Integer(TVCDiffResult.SUCCESS)) then
  begin
    Result := False;
    Exit;
  end;

  DeltaHeaderLength := FChunk.ParsedSize - FDeltaEncodingStart;
  TotalLen := DeltaHeaderLength + AAddRunLength + AInstructionsLength + AAddressLength;

  if (FDeltaEncodingLength <> TotalLen) then
  begin
    FReturnCode := Integer(TVCDiffResult.ERRROR);
    Result := False;
    Exit;
  end;

  Result := True;
end;

function TWindowDecoder.ParseSourceSegmentLengthAndPosition(const AFrom: Int64; var ASourceLength, ASourcePosition: Int64): Boolean;
var
  OutLength, OutPos: Integer;
  SegmentEnd: Int64;
begin
  if (not ParseInt32(OutLength)) then
  begin
    FSourceLength := 0;
    FSourcePosition := 0;
    Result := False;
    Exit;
  end;

  FSourceLength := OutLength;
  if (FSourceLength > AFrom) then
  begin
    FReturnCode := Integer(TVCDiffResult.ERRROR);
    FSourceLength := 0;
    FSourcePosition := 0;
    Result := False;
    Exit;
  end;

  if(not ParseInt32(OutPos)) then
  begin
    FSourcePosition := 0;
    FSourceLength := 0;
    Result := False;
    Exit;
  end;

  FSourcePosition := OutPos;
  if (FSourcePosition > AFrom) then
  begin
    FReturnCode := Integer(TVCDiffResult.ERRROR);
    FSourceLength := 0;
    FSourcePosition := 0;
    Result := False;
    Exit;
  end;

  SegmentEnd := ASourcePosition + ASourceLength;
  if (SegmentEnd > AFrom) then
  begin
    FReturnCode := Integer(TVCDiffResult.ERRROR);
    FSourceLength := 0;
    FSourcePosition := 0;
    Result := False;
    Exit;
  end;

  Result := True;
end;

function TWindowDecoder.ParseUInt32(var Value: Cardinal): Boolean;
var
  Parsed: Int64;
begin
  if (Integer(TVCDiffResult.SUCCESS) <> FReturnCode) then
  begin
    Value := 0;
    Result := False;
    Exit;
  end;

  if (FChunk.IsEmpty) then
  begin
    FReturnCode := Integer(TVCDiffResult.EOD);
    Value := 0;
    Result := False;
    Exit;
  end;

  Parsed := TVarIntBE.ParseInt64(FBuffer);

  if (Parsed = Integer(TVCDiffResult.ERRROR)) or (Parsed = Integer(TVCDiffResult.EOD)) then
  begin
    Value := 0;
    Result := False;
    Exit;
  end;

  if (Parsed > $FFFFFFFF) then
  begin
    FReturnCode := Integer(TVCDiffResult.ERRROR);
    Value := 0;
    Result := False;
    Exit;
  end;

  FChunk.Position := FBuffer.Position;
  Value := Cardinal(Parsed);
  Result := True;
end;

function TWindowDecoder.ParseWindowIndicatorAndSegment(
    const ADictionarySize, ADecodedTargetSize: Int64;
    const AAllowVCDTarget: Boolean; var AWinIndicator: Byte;
    var ASourceSegmentLength, ASourceSegmentPosition: Int64): Boolean;
var
  SourceFlags: Integer;
begin
  if (not ParseByte(AWinIndicator)) then
  begin
    FWinIndicator := 0;
    ASourceSegmentLength := 0;
    ASourceSegmentPosition := 0;
    Result := False;
    Exit;
  end;

  SourceFlags := FWinIndicator and (Integer(TVCDiffWindowFlags.VCDSOURCE) or Integer(TVCDiffWindowFlags.VCDTARGET));

  case SourceFlags of
    Integer(TVCDiffWindowFlags.VCDSOURCE):
      begin
        Result := ParseSourceSegmentLengthAndPosition(ADictionarySize, ASourceSegmentLength, ASourceSegmentPosition);
        Exit;
      end;
    Integer(TVCDiffWindowFlags.VCDTARGET):
      begin
        if (not AAllowVCDTarget) then
        begin
          FWinIndicator := 0;
          ASourceSegmentLength := 0;
          ASourceSegmentPosition := 0;
          FReturnCode := Integer(TVCDiffResult.ERRROR);
          Result := False;
          Exit;
        end;

        Result := ParseSourceSegmentLengthAndPosition(ADecodedTargetSize, ASourceSegmentLength, ASourceSegmentPosition);
        Exit;
      end;
    Integer(TVCDiffWindowFlags.VCDSOURCE) or Integer(TVCDiffWindowFlags.VCDTARGET):
      begin
        FWinIndicator := 0;
        ASourceSegmentPosition := 0;
        ASourceSegmentLength := 0;
        Result := False;
        Exit;
      end;
  end;

  FWinIndicator := 0;
  ASourceSegmentPosition := 0;
  ASourceSegmentLength := 0;
  Result := False;
end;

function TWindowDecoder.ParseWindowLengths(var ATargetWindowLength: Int64): Boolean;
var
  DeltaLength, OutTargetLength: Integer;
begin
  if (not ParseInt32(DeltaLength)) then
  begin
    ATargetWindowLength := 0;
    Result := False;
    Exit;
  end;

  FDeltaEncodingLength := DeltaLength;

  FDeltaEncodingStart := FChunk.ParsedSize;

  if(not ParseInt32(OutTargetLength)) then
  begin
    ATargetWindowLength := 0;
    Result := False;
    Exit;
  end;

  ATargetWindowLength := OutTargetLength;
  Result := True;
end;

{ TWindowDecoder.TParseableChunk }

constructor TWindowDecoder.TParseableChunk.Create(const S, Len: Int64);
begin
  FStart := S;
  FLimit := S + Len;
  FPosition := S;
end;

function TWindowDecoder.TParseableChunk.GetIsEmpty: Boolean;
begin
  Result := UnparsedSize = 0;
end;

function TWindowDecoder.TParseableChunk.GetParsedSize: Int64;
begin
  Result := FPosition - FStart;
end;

function TWindowDecoder.TParseableChunk.GetUnparsedSize: Int64;
begin
  Result := FLimit - FPosition;
end;

procedure TWindowDecoder.TParseableChunk.SetPosition(const Value: Int64);
begin
  if (FPosition < FStart) then Exit;
  if (Fposition > FLimit) then Exit;
  FPosition := Value;
end;

end.
