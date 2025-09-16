unit VCDiff.Encoders.VCCoder;

interface
uses
  System.Classes, System.SysUtils, System.Math, VCDiff.Shared.IByteBuffer,
  VCDiff.Shared.ByteStreamWriter, VCDiff.Shared.ByteStreamReader,
  VCDiff.Encoders.RollingHash, VCDiff.Includes.Include, VCDiff.Encoders.BlockHash,
  VCDiff.Encoders.ChunkEncoder, VCDiff.Shared.ByteBuffer;

type
  TVCCoder = class
  private
    FOldData: IByteBuffer;
    FNewData: IByteBuffer;
    FOutput: TByteStreamWriter;
    FHasher: TRollingHash;
    FBufferSize: Integer;

    class var MagicBytes: TBytes;
    class var MagicBytesExtended: TBytes;
    class constructor Create;
  public
    /// <summary>
    /// The easy public structure for encoding into a vcdiff format
    /// Simply instantiate it with the proper streams and use the Encode() function.
    /// Does not check if data is equal already. You will need to do that.
    /// Returns VCDiffResult: should always return success, unless either the dict or the target streams have 0 bytes
    /// See the VCDecoder for decoding vcdiff format
    /// </summary>
    /// <param name="dict">The dictionary (previous data)</param>
    /// <param name="target">The new data</param>
    /// <param name="sout">The output stream</param>
    /// <param name="maxBufferSize">The maximum buffer size for window chunking. It is in Megabytes. 2 would mean 2 megabytes etc. Default is 1.</param>
    constructor Create(const ADict, ATarget, AOutput: TStream; const AMaxBufferSize: Integer = 1); virtual;

    destructor Destroy; override;

    /// <summary>
    /// Encodes the file
    /// </summary>
    /// <param name="interleaved">Set this to true to enable SDHC interleaved vcdiff google format</param>
    /// <param name="checksum">Set this to true to add checksum for encoded data windows</param>
    /// <returns></returns>
    function Encode(const AInterleaved: Boolean = False; const AChecksum: Boolean = False): TVCDiffResult;
  end;

implementation

{ TVCCoder }

constructor TVCCoder.Create(const ADict, ATarget, AOutput: TStream; const AMaxBufferSize: Integer);
begin
  FOldData := TByteStreamReader.Create(ADict);
  FNewData := TByteStreamReader.Create(ATarget);
  FOutput := TByteStreamWriter.Create(AOutput);
  FHasher := TRollingHash.Create(TBlockHash.BlockSize);
  FBufferSize := System.Math.Max(AMaxBufferSize, 1) * 1024 * 1024;
end;

destructor TVCCoder.Destroy;
begin
  FOldData := nil;  // Ref counted
  FNewData := nil;  // Ref counted
  FOutput.Free;
  FHasher.Free;

  inherited;
end;

class constructor TVCCoder.Create;
begin
  MagicBytes := [$D6, $C3, $C4, $00, $00];
  MagicBytesExtended := [$D6, $C3, $C4, Byte('S'), $00];
end;

function TVCCoder.Encode(const AInterleaved, AChecksum: Boolean): TVCDiffResult;
var
  Dictionary: TBlockHash;
  Chunker: TChunkEncoder;
  NTarget: IByteBuffer;
begin
  if (FNewData.Size = 0) or (FOldData.Size = 0) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  Result := TVCDiffResult.SUCCESS;

  FOldData.Position := 0;
  FNewData.Position := 0;

  //file header
  //write magic bytes
  if (not AInterleaved) and (not AChecksum) then
  begin
    FOutput.WriteBytes(MagicBytes);
  end
  else
  begin
    FOutput.WriteBytes(MagicBytesExtended);
  end;

  //buffer the whole olddata (dictionary)
  //otherwise it will be a slow process
  //even Google's version reads in the entire dictionary file to memory
  //it is just faster that way because of having to move the memory pointer around
  //to find all the hash comparisons and stuff.
  //It is much slower trying to random access read from file with FileStream class
  //however the newData is read in chunks and processed for memory efficiency and speed
  FOldData.BufferAll;

  //read in all the dictionary it is the only thing that needs to be
  Chunker := nil;
  Dictionary := TBlockHash.Create(FOldData, 0, FHasher);
  try
    Dictionary.AddAllBlocks;
    FOldData.Position := 0;

    Chunker := TChunkEncoder.Create(Dictionary, FOldData, FHasher, AInterleaved, AChecksum);

    while (FNewData.CanRead) do
    begin
      NTarget := TByteBuffer.Create(FNewData.ReadBytes(FBufferSize));
      Chunker.EncodeChunk(NTarget, FOutput);
    end;

  finally
    Chunker.Free;
    Dictionary.Free;
  end;
end;

end.
