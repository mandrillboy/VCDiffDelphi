unit VCDiff.Encoders.BlockHash;

interface
uses
  System.Classes, System.SysUtils, System.Math, VCDiff.Encoders.RollingHash, VCDiff.Shared.IByteBuffer;

type
  TBlockHash = class
  private
    class var FBlockSize: Integer;
    class var MaxMatchesToCheck: Integer;
    class constructor Create;
    class function GetBlockSize: Integer; static;
    class procedure SetBlockSize(const Value: Integer); static;
  private
    FSourceData: IByteBuffer;
    FOffset: Int64;
    FHashTableMask: UInt64;
    FLastBlockAdded: Int64;
    FHashTable: TArray<Int64>;
    FNextBlockTable: TArray<Int64>;
    FLastBlockTable: TArray<Int64>;
    FTableSize: Int64;
    FHasher: TRollingHash;

    const MaxProbes = 16;

  public
    type TMatch = class
    private
      FSize: Int64;
      FSourceOffset: Int64;
      FTargetOffset: Int64;
    public
      procedure ReplaceIfBetterMatch(const ACSize, ASourceOffset, ATargetOffset: Int64);
      function Size: Int64;
      function SourceOffset: Int64;
      function TargetOffset: Int64;
    end;
  public
    /// <summary>
    /// Create a hash lookup table for the data
    /// </summary>
    /// <param name="AInputStream">the data to create the table for</param>
    /// <param name="AOffset">the offset usually 0</param>
    /// <param name="AHasher">the hashing method</param>
    constructor Create(const AInputStream: IByteBuffer; const AOffset: Integer; const AHasher: TRollingHash); virtual;

    class property BlockSize: Integer read GetBlockSize write SetBlockSize;

    function Source: IByteBuffer;
    function SourceSize: Int64;
    procedure SetTablesToInvalid;
    function CalcTableSize: Int64;
    procedure AddOneIndexHash(const Index: Integer; const Hash: UInt64);
    function NextIndexToAdd: Int64;
    procedure AddAllBlocksThroughIndex(const AIndex: Int64);
    function BlocksCount: Int64;
    function TableSize: Int64;
    function GetTableIndex(const Hash: UInt64): Int64;

    /// <summary>
    /// Finds the best matching block for the candidate
    /// </summary>
    /// <param name="hash">the hash to look for</param>
    /// <param name="candidateStart">the start position</param>
    /// <param name="targetStart">the target start position</param>
    /// <param name="targetSize">the data left to encode</param>
    /// <param name="target">the target buffer</param>
    /// <param name="m">the match object to use</param>
    procedure FindBestMatch(const Hash: UInt64; const CandidateStart, TargetStart, TargetSize: Int64; const Target: IByteBuffer; const m: TMatch);
    procedure AddBlock(const AHash: UInt64);
    procedure AddAllBlocks;
    function BlockContentsMatch(const ABlock1, ATargetOffset: Int64; const ATarget: IByteBuffer): Boolean;
    function BlockCompareWords(const ATarget: IByteBuffer): Boolean;
    function FirstMatchingBlock(const AHash: UInt64; const ATargetOffset: Int64; const ATarget: IByteBuffer): Int64;
    function NextMatchingBlock(const ABlockNumber, ATargetOffset: Int64; const ATarget: IByteBuffer): Int64;
    function SkipNonMatchingBlocks(const ABlockNumber, ATargetOffset: Int64; const ATarget: IByteBuffer): Int64;
    function MatchingBytesToLeft(const AStart, ATargetStart: Int64; const ATarget: IByteBuffer; const AMaxBytes: Int64): Int64;
    function MatchingBytesToRight(const ALimit, ATargetStart: Int64; const ATarget: IByteBuffer; const AMaxBytes: Int64): Int64;
    function TooManyMatches(var AMatchCounter: Integer): Boolean;
  end;

implementation

{ TBlockHash }

class constructor TBlockHash.Create;
begin
  FBlockSize := 16;

  if (FBlockSize >= 32) then
    MaxMatchesToCheck := 32
  else
    MaxMatchesToCheck := (32 * (32 div BlockSize));
end;

procedure TBlockHash.AddAllBlocks;
begin
  AddAllBlocksThroughIndex(FSourceData.Size);
end;

procedure TBlockHash.AddAllBlocksThroughIndex(const AIndex: Int64);
var
  LastAdded, EndLimit, LastLegalHashIndex, Offset, Limit: Int64;
begin
  if (AIndex > FSourceData.Size) then Exit;

  LastAdded := FLastBlockAdded * FBlockSize;

  if (AIndex <= LastAdded) then Exit;

  if (FSourceData.Size < FBlockSize) then Exit;

  EndLimit := AIndex;
  LastLegalHashIndex := (FSourceData.Size - FBlockSize);

  if (EndLimit > LastLegalHashIndex) then
    EndLimit := LastLegalHashIndex + 1;

  Offset := FSourceData.Position + NextIndexToAdd;
  Limit := FSourceData.Position + EndLimit;
  FSourceData.Position := Offset;

  while (Offset < Limit) do
  begin
    AddBlock(FHasher.Hash(FSourceData.ReadBytes(FBlockSize)));
    Offset := Offset + FBlockSize;
  end;
end;

procedure TBlockHash.AddBlock(const AHash: UInt64);
var
  BlockNumber, TotalBlocks, TableIndex, FirstMatching, LastMatching: Int64;
begin
  BlockNumber := FLastBlockAdded + 1;
  TotalBlocks := BlocksCount;

  if (BlockNumber >= TotalBlocks) then Exit;

  if (FNextBlockTable[BlockNumber] <> -1) then Exit;

  TableIndex := GetTableIndex(AHash);
  FirstMatching := FHashTable[TableIndex];
  if (FirstMatching < 0) then
  begin
    FHashTable[TableIndex] := BlockNumber;
    FLastBlockTable[BlockNumber] := BlockNumber;
  end
  else
  begin
    LastMatching := FLastBlockTable[FirstMatching];
    if (FNextBlockTable[LastMatching] <> -1) then Exit;
    FNextBlockTable[LastMatching] := BlockNumber;
    FLastBlockTable[FirstMatching] := BlockNumber;
  end;

  FLastBlockAdded := BlockNumber;
end;

procedure TBlockHash.AddOneIndexHash(const Index: Integer; const Hash: UInt64);
begin
  if (Index = NextIndexToAdd) then
    AddBlock(Hash);
end;

function TBlockHash.BlockCompareWords(const ATarget: IByteBuffer): Boolean;
var
  i: Integer;
  SourceLength, TargetLength, Offset1, Offset2: Int64;
  lb, rb: Byte;
begin
  Result := False;

  //we already compared the first byte so moving on!
  i := 1;
  SourceLength := FSourceData.Size;
  TargetLength := ATarget.Size;
  Offset1 := FSourceData.Position;
  Offset2 := ATarget.Position;

  while (i < BlockSize) do
  begin
    if (i + Offset1 >= SourceLength) or (i + Offset2 >= TargetLength) then Exit;

    lb := FSourceData.ReadByte;
    rb := ATarget.ReadByte;

    if (lb <> rb) then Exit;

    Inc(i);
  end;

  Result := True;
end;

function TBlockHash.BlockContentsMatch(const ABlock1, ATargetOffset: Int64; const ATarget: IByteBuffer): Boolean;
var
  lb, rb: Byte;
begin
  //this sets up the positioning of the buffers
  //as well as testing the first byte
  FSourceData.Position := ABlock1 * BlockSize;
  if (not FSourceData.CanRead) then
  begin
    Result := False;
    Exit;
  end;

  lb := FSourceData.ReadByte;
  ATarget.Position := ATargetOffset;
  if (not ATarget.CanRead) then
  begin
    Result := False;
    Exit;
  end;

  rb := ATarget.ReadByte;

  if (lb <> rb) then
  begin
    Result := False;
    Exit;
  end;

  Result := BlockCompareWords(ATarget);
end;

function TBlockHash.BlocksCount: Int64;
begin
  Result := FSourceData.Size div BlockSize;
end;

function TBlockHash.CalcTableSize: Int64;
var
  min, size: Int64;
begin
  min := (FSourceData.Size div SizeOf(Integer)) + 1;
  size := 1;

  while (size < min) do
  begin
    size := size shl 1;

    if (size <= 0) then
    begin
      Result := 0;
      Exit;
    end;
  end;

  if ((size and (size - 1)) <> 0) then
  begin
    Result := 0;
    Exit;
  end;

  if ((FSourceData.Size > 0) and (size > (min * 2))) then
  begin
    Result := 0;
    Exit;
  end;

  Result := size;
end;

constructor TBlockHash.Create(const AInputStream: IByteBuffer; const AOffset: Integer; const AHasher: TRollingHash);
begin
  if (FBlockSize >= 32) then
    MaxMatchesToCheck := 32
  else
    MaxMatchesToCheck := (32 * (32 div BlockSize));


  FHasher := AHasher;
  FSourceData := AInputStream;
  FOffset := AOffset;
  FTableSize := CalcTableSize;

  if (FTableSize = 0) then raise Exception.Create('BlockHash Table Size is Invalid = 0');

  FHashTableMask := UInt64(tableSize - 1);
  SetLength(FHashTable, FTableSize);
  SetLength(FNextBlockTable, BlocksCount);
  SetLength(FLastBlockTable, BlocksCount);
  FLastBlockAdded := -1;
  SetTablesToInvalid;
end;

procedure TBlockHash.FindBestMatch(const Hash: UInt64; const CandidateStart, TargetStart, TargetSize: Int64; const Target: IByteBuffer; const m: TMatch);
var
  MatchCounter: Integer;
  BlockNumber, SourceMatchOffset, {SourceStart, }SourceMatchEnd, TargetMatchOffset,
  TargetMatchEnd, MatchSize, LimitBytesToLeft, LeftMatching, SourceBytesToRight,
  TargetBytesToRight, RightLimit, RightMatching: Int64;
begin
  MatchCounter := 0;

  BlockNumber := FirstMatchingBlock(Hash, CandidateStart, Target);

  while (BlockNumber >= 0) and (not TooManyMatches(matchCounter)) do
  begin
    SourceMatchOffset := BlockNumber * BlockSize;
//    SourceStart := BlockNumber * BlockSize;
    SourceMatchEnd := SourceMatchOffset + BlockSize;
    TargetMatchOffset := CandidateStart - TargetStart;
    TargetMatchEnd := TargetMatchOffset + BlockSize;

    MatchSize := BlockSize;

    LimitBytesToLeft := System.Math.Min(SourceMatchOffset, TargetMatchOffset);
    LeftMatching := MatchingBytesToLeft(SourceMatchOffset, TargetStart + TargetMatchOffset, Target, LimitBytesToLeft);

    SourceMatchOffset := SourceMatchOffset - LeftMatching;
    TargetMatchOffset := TargetMatchOffset- LeftMatching;
    MatchSize := MatchSize + LeftMatching;

    SourceBytesToRight := FSourceData.Size - SourceMatchEnd;
    TargetBytesToRight := TargetSize - TargetMatchEnd;
    RightLimit := Min(SourceBytesToRight, TargetBytesToRight);

    RightMatching := MatchingBytesToRight(SourceMatchEnd, TargetStart + TargetMatchEnd, Target, RightLimit);
    MatchSize := MatchSize + RightMatching;
//    SourceMatchEnd := SourceMatchEnd + RightMatching;
//    TargetMatchEnd := TargetMatchEnd + RightMatching;
    m.ReplaceIfBetterMatch(MatchSize, SourceMatchOffset + FOffset, TargetMatchOffset);

    BlockNumber := NextMatchingBlock(BlockNumber, CandidateStart, Target);
  end;
end;

function TBlockHash.FirstMatchingBlock(const AHash: UInt64; const ATargetOffset: Int64; const ATarget: IByteBuffer): Int64;
begin
  Result := SkipNonMatchingBlocks(FHashTable[GetTableIndex(AHash)], ATargetOffset, ATarget);
end;

class function TBlockHash.GetBlockSize: Integer;
begin
  Result := FBlockSize;
end;

function TBlockHash.GetTableIndex(const Hash: UInt64): Int64;
begin
  Result := Int64(Hash and FHashTableMask);
end;

function TBlockHash.MatchingBytesToLeft(const AStart, ATargetStart: Int64; const ATarget: IByteBuffer; const AMaxBytes: Int64): Int64;
var
  SourceIndex, TargetIndex: Int64;
  lb, rb: Byte;
begin
  Result := 0;
  SourceIndex := AStart;
  TargetIndex := ATargetStart;

  while (Result < AMaxBytes) do
  begin
    Dec(SourceIndex);
    Dec(TargetIndex);
    if (SourceIndex < 0) or (TargetIndex < 0) then Break;
    //has to be done this way or a race condition will happen
    //if the sourcce and target are the same buffer
    FSourceData.Position := SourceIndex;
    lb := FSourceData.ReadByte;
    ATarget.Position := TargetIndex;
    rb := ATarget.ReadByte;
    if (lb <> rb) then Break;
    Inc(Result);
  end;
end;

function TBlockHash.MatchingBytesToRight(const ALimit, ATargetStart: Int64; const ATarget: IByteBuffer; const AMaxBytes: Int64): Int64;
var
  SourceIndex, TargetIndex, SourceLength, TargetLength: Int64;
  lb, rb: Byte;
begin
  SourceIndex := ALimit;
  TargetIndex := ATargetStart;
  Result := 0;
  SourceLength := FSourceData.Size;
  TargetLength := ATarget.Size;
  FSourceData.Position := ALimit;
  ATarget.Position := ATargetStart;
  while (Result < AMaxBytes) do
  begin
    if (SourceIndex >= SourceLength) or (TargetIndex >= TargetLength) then Break;
    if (not FSourceData.CanRead) then Break;
    lb := FSourceData.ReadByte;
    if (not ATarget.CanRead) then Break;
    rb := ATarget.ReadByte;
    if (lb <> rb) then Break;
    Inc(TargetIndex);
    Inc(SourceIndex);
    Inc(Result);
  end;
end;

function TBlockHash.NextIndexToAdd: Int64;
begin
  Result := (FLastBlockAdded + 1) * FBlockSize;
end;

function TBlockHash.NextMatchingBlock(const ABlockNumber, ATargetOffset: Int64; const ATarget: IByteBuffer): Int64;
begin
  if (ABlockNumber >= BlocksCount) then
  begin
    Result := -1;
    Exit;
  end;

  Result := SkipNonMatchingBlocks(FNextBlockTable[ABlockNumber], ATargetOffset, ATarget);
end;

class procedure TBlockHash.SetBlockSize(const Value: Integer);
begin
  if (Value >= 2) then
    FBlockSize := Value;
end;

procedure TBlockHash.SetTablesToInvalid;
begin
  for var i := 0 to Length(FNextBlockTable)-1 do
  begin
    FLastBlockTable[i] := -1;
    FNextBlockTable[i] := -1;
  end;

  for var i := 0 to Length(FHashTable)-1 do
  begin
    FHashTable[i] := -1;
  end;
end;

function TBlockHash.SkipNonMatchingBlocks(const ABlockNumber, ATargetOffset: Int64; const ATarget: IByteBuffer): Int64;
var
  Probes: Integer;
begin
  Probes := 0;
  Result := ABlockNumber;
  while (Result >= 0) and (not BlockContentsMatch(Result, ATargetOffset, ATarget)) do
  begin
    Inc(Probes);
    if (Probes > MaxProbes) then
    begin
      Result := -1;
      Exit;
    end;

    Result := FNextBlockTable[Result];
  end;
end;

function TBlockHash.Source: IByteBuffer;
begin
  Result := FSourceData;
end;

function TBlockHash.SourceSize: Int64;
begin
  Result := FSourceData.Size;
end;

function TBlockHash.TableSize: Int64;
begin
  Result := FTableSize;
end;

function TBlockHash.TooManyMatches(var AMatchCounter: Integer): Boolean;
begin
  Inc(AMatchCounter);
  Result := (AMatchCounter > MaxMatchesToCheck);
end;

{ TBlockHash.TMatch }

procedure TBlockHash.TMatch.ReplaceIfBetterMatch(const ACSize, ASourceOffset, ATargetOffset: Int64);
begin
  if (ACSize > FSize) then
  begin
    FSize := ACSize;
    FSourceOffset := ASourceOffset;
    FTargetOffset := ATargetOffset;
  end;
end;

function TBlockHash.TMatch.Size: Int64;
begin
  Result := FSize;
end;

function TBlockHash.TMatch.SourceOffset: Int64;
begin
  Result := FSourceOffset;
end;

function TBlockHash.TMatch.TargetOffset: Int64;
begin
  Result := FTargetOffset;
end;

end.
