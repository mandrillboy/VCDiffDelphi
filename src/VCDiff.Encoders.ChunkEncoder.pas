unit VCDiff.Encoders.ChunkEncoder;

interface
uses
  System.Classes, System.SysUtils,
  VCDiff.Encoders.BlockHash, VCDiff.Encoders.RollingHash, VCDiff.Shared.IByteBuffer,
  VCDiff.Shared.ByteStreamWriter, VCDiff.Encoders.WindowEncoder, VCDiff.Shared.Checksum;

type
  TChunkEncoder = class
  private
    FDictionary: TBlockHash;
    FOldData: IByteBuffer;
    FNewData: IByteBuffer;
    FWindowEncoder: TWindowEncoder;
    FHasher: TRollingHash;
    FInterleaved: Boolean;
    FHasChecksum: Boolean;
    class var FMinBlockSize: Integer;
    class constructor Create;
    class procedure SetMinBlockSize(const Value: Integer); static;
  public
    /// <summary>
    /// Performs the actual encoding of a chunk of data into the VCDiff format
    /// </summary>
    /// <param name="dictionary">The dictionary hash table</param>
    /// <param name="oldData">The data for the dictionary hash table</param>
    /// <param name="hash">The rolling hash object</param>
    /// <param name="interleaved">Whether to interleave the data or not</param>
    /// <param name="checksum">Whether to include checksums for each window</param>
    constructor Create(const ADictionary: TBlockHash; const AOldData: IByteBuffer; const AHash: TRollingHash; const AInterleaved: Boolean = False; const AChecksum: Boolean = False);
    destructor Destroy; override;

    /// <summary>
    /// Encodes the data using the settings from initialization
    /// </summary>
    /// <param name="newData">the target data</param>
    /// <param name="sout">the out stream</param>
    procedure EncodeChunk(const ANewData: IByteBuffer; const AOutputStream: TByteStreamWriter);
    // currently does not support looking in target
    // only the dictionary
    function EncodeCopyForBestMatch(const Hash: UInt64; const CandidateStart, UnencodedStart, UnencodedSize: Int64): Int64;
    class property MinBlockSize: Integer read FMinBlockSize write SetMinBlockSize;
  end;

implementation

{ TChunkEncoder }

class constructor TChunkEncoder.Create;
begin
  FMinBlockSize := 32;
end;

constructor TChunkEncoder.Create(const ADictionary: TBlockHash; const AOldData: IByteBuffer; const AHash: TRollingHash; const AInterleaved, AChecksum: Boolean);
begin
  FHasChecksum := AChecksum;
  FHasher := AHash;
  FOldData := AOldData;
  FDictionary := ADictionary;
  FInterleaved := AInterleaved;
end;

destructor TChunkEncoder.Destroy;
begin
  FreeAndNil(FWindowEncoder);
  inherited;
end;

procedure TChunkEncoder.EncodeChunk(const ANewData: IByteBuffer; const AOutputStream: TByteStreamWriter);
var
  Checksum: Cardinal;
  Bytes: TBytes;
  NextEncode, TargetEnd, StartOfLastBlock, CandidatePos, BytesEncoded: Int64;
  Hash: UInt64;
  Peek0, Peek1: Byte;
  Len: Integer;
begin
  Checksum := 0;

  ///If checksum needed
  ///Generate Adler32 checksum for the incoming bytes
  if (FHasChecksum) then
  begin
    ANewData.Position := 0;
    Bytes := ANewData.ReadBytes(Integer(ANewData.Size));
    Checksum := TChecksum.ComputeAdler32(Bytes);
    Bytes := [];
  end;

  FreeAndNil(FWindowEncoder);
  FWindowEncoder := TWindowEncoder.Create(FOldData.Size, Checksum, Finterleaved, fhasChecksum);

  FOldData.Position := 0;
  ANewData.Position := 0;

  FNewData := ANewData;
  NextEncode := FNewData.Position;
  TargetEnd := FNewData.Size;
  StartOfLastBlock := TargetEnd - TBlockHash.BlockSize;
  CandidatePos := NextEncode;

  //create the first hash
  Hash := FHasher.Hash(FNewData.PeekBytes(TBlockHash.BlockSize));

  while True do
  begin
    //if less than block size exit and then write as an ADD
    if (FNewData.Size - NextEncode < TBlockHash.BlockSize) then Break;

    //try and encode the copy and add instructions that best match
      BytesEncoded := EncodeCopyForBestMatch(Hash, CandidatePos, NextEncode, TargetEnd);

    if (BytesEncoded > 0) then
    begin
      NextEncode := NextEncode + BytesEncoded;
      CandidatePos := NextEncode;

      if (CandidatePos > StartOfLastBlock) then Break;

      FNewData.Position := CandidatePos;
      //cannot use rolling hash since we skipped so many
      Hash := FHasher.Hash(FNewData.ReadBytes(TBlockHash.BlockSize));
    end
    else
    begin
      if (CandidatePos + 1 > StartOfLastBlock) then Break;

      //update hash requires the first byte of the last hash as well as the byte that is first byte pos + blockSize
      //in order to properly calculate the rolling hash
      FNewData.Position := CandidatePos;
      Peek0 := FNewData.ReadByte;
      FNewData.Position := CandidatePos + TBlockHash.BlockSize;
      Peek1 := FNewData.ReadByte;
      Hash := FHasher.UpdateHash(Hash, Peek0, Peek1);
      Inc(CandidatePos);
    end;
  end;

  //Add the rest of the data that was not encoded
  if (NextEncode < FNewData.Size) then
  begin
    Len := Integer(FNewData.Size - NextEncode);
    FNewData.Position := NextEncode;
    FWindowEncoder.Add(FNewData.ReadBytes(Len));
  end;

  //output the final window
  FWindowEncoder.Output(AOutputStream);
end;

function TChunkEncoder.EncodeCopyForBestMatch(const Hash: UInt64; const CandidateStart, UnencodedStart, UnencodedSize: Int64): Int64;
var
  BestMatch: TBlockHash.TMatch;
begin
  BestMatch := TBlockHash.TMatch.Create;
  try

    FDictionary.FindBestMatch(Hash, CandidateStart, UnencodedStart, UnencodedSize, FNewData, BestMatch);

    if (BestMatch.Size < MinBlockSize) then
    begin
      Result := 0;
      Exit;
    end;

    if (BestMatch.TargetOffset > 0) then
    begin
      FNewData.Position := UnencodedStart;
      FWindowEncoder.Add(FNewData.ReadBytes(Integer(BestMatch.TargetOffset)));
    end;

    FWindowEncoder.Copy(Integer(BestMatch.SourceOffset), Integer(BestMatch.Size));

    Result := BestMatch.Size + BestMatch.TargetOffset;

  finally
    BestMatch.Free;
  end;
end;

class procedure TChunkEncoder.SetMinBlockSize(const Value: Integer);
begin
  if (Value < 2) or (Value < TBlockHash.BlockSize) then Exit;
  FMinBlockSize := Value;
end;

end.
