unit VCDiff.Decoders.CustomCodeTableDecoder;

interface
uses
  System.Classes, System.SysUtils, VCDiff.Shared.CodeTable,  VCDiff.Shared.ByteBuffer,
  VCDiff.Shared.IByteBuffer, VCDiff.Includes.Include, VCDiff.Shared.VarIntBE;

type
  TCustomCodeTableDecoder = class
  private
    FNearSize: Byte;
    FSameSize: Byte;
    FTable: TCodeTable;
    function StreamToArray(const AStream: TStream): TBytes;
  public
    function Decode(const ASource: IByteBuffer): TVCDiffResult;
    property NearSize: Byte read FNearSize;
    property SameSize: Byte read FSameSize;
    property CustomTable: TCodeTable read FTable;
  end;

implementation
uses
  VCDiff.Decoders.VCDecoder;

{ TCustomCodeTableDecoder }

function TCustomCodeTableDecoder.Decode(const ASource: IByteBuffer): TVCDiffResult;
var
  LengthOfCodeTable: Integer;
  CodeTable: IByteBuffer;
  Dictionary: IByteBuffer;
  OutputStream: TMemoryStream;
  BytesWritten: Int64;
  Decoder: TVCDecoder;
begin
//  Result := TVCDiffResult.SUCCESS;

  //the custom codetable itself is a VCDiff file but it is required to be encoded with the standard table
  //the length should be the first thing after the hdr_indicator if not supporting compression
  //at least according to the RFC specs.
  LengthOfCodeTable := TVarIntBE.ParseInt32(ASource);

  if (LengthOfCodeTable = 0) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  CodeTable := TByteBuffer.Create(ASource.ReadBytes(LengthOfCodeTable));

  //according to the RFC specifications the next two items will be the size of near and size of same
  //they are bytes in the RFC spec, but for some reason Google uses the varint to read which does
  //the same thing if it is a single byte
  //but I am going to just read in bytes because it is the RFC standard
  FNearSize := CodeTable.ReadByte;
  FSameSize := CodeTable.ReadByte;

  if(NearSize = 0) or (FSameSize = 0) {or (FNearSize > Byte.MaxValue) or (FSameSize > Byte.MaxValue)} then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  FTable := TCodeTable.Create;
  //get the original bytes of the default codetable to use as a dictionary
  Dictionary := Ftable.GetBytes;

  //Decode the code table VCDiff file itself
  //stream the decoded output into a memory stream
  Decoder := nil;
  OutputStream := TMemoryStream.Create;
  try
    Decoder := TVCDecoder.Create(Dictionary, CodeTable, OutputStream);
    Result := Decoder.Start;

    if (Result <> TVCDiffResult.SUCCESS) then Exit;

    BytesWritten := 0;
    Result := Decoder.Decode(BytesWritten);

    if (Result <> TVCDiffResult.SUCCESS) or (BytesWritten = 0) then
    begin
      Result := TVCDiffResult.ERRROR;
      Exit;
    end;

    //set the new table data that was decoded
    if (not FTable.SetBytes(StreamToArray(OutputStream))) then
    begin
      Result := TVCDiffResult.ERRROR;
      Exit;
    end;

  finally
    Decoder.Free;
    OutputStream.Free;
  end;
end;

function TCustomCodeTableDecoder.StreamToArray(const AStream: TStream): TBytes;
begin
  SetLength(Result, AStream.Size);
  AStream.Position := 0;
  AStream.ReadBuffer(Result, AStream.Size);
end;

end.
