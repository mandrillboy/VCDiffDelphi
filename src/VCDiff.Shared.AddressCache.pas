unit VCDiff.Shared.AddressCache;

interface
uses
  System.Classes, System.SysUtils, VCDiff.Includes.Include, VCDiff.Shared.ByteBuffer,
  VCDiff.Shared.VarIntBE;

type
  TAddressCache = class
  private
    FNearSize: Byte;
    FSameSize: Byte;
    FNearCache: TArray<Int64>;
    FSameCache: TArray<Int64>;
    FNextSlot: Integer;
    function GetFirstNear: Byte;
    function GetFirstSame: Byte;
    function GetLast: Byte;
    const DefaultNearCacheSize: Byte = 4;
    const DefaultSameCacheSize: Byte = 3;
  public
    constructor Create; overload; virtual;
    constructor Create(const ANearSize, ASameSize: Byte); overload; virtual;

    class function IsSelfMode(const mode: Byte): Boolean; static;
    class function IsHereMode(const mode: Byte): Boolean; static;
    function IsNearMode(const mode: Byte): Boolean;
    function IsSameMode(const mode: Byte): Boolean;

    class function DecodeSelfAddress(const encoded: Int64): Int64; static;
    class function DecodeHereAddress(const encoded, here: Int64): Int64; static;
    function DecodeNearAddress(const mode: Byte; const encoded: Int64): Int64;
    function DecodeSameAddress(const mode: Byte; const encoded: Int64): Int64;
    function WriteAddressAsVarint(const mode: Byte): Boolean;
    function NearAddress(const pos: Integer): Int64;
    function SameAddress(const pos: Integer): Int64;
    procedure UpdateCache(const address: Int64);
    function EncodeAddress(const address, here: Int64; var encoded: Int64): Byte;
    function IsDecodedAddressValid(const decoded, here: Int64): Boolean;
    function DecodeAddress(const here: Int64; const mode: Byte; const AInputStream: TByteBuffer): Int64;

    class function DefaultLast: Byte; static;

    property NearSize: Byte read FNearSize;
    property SameSize: Byte read FSameSize;
    property FirstNear: Byte read GetFirstNear;
    property FirstSame: Byte read GetFirstSame;
    property Last: Byte read GetLast;
  end;

implementation

{ TAddressCache }

constructor TAddressCache.Create;
begin
  FSameSize := DefaultSameCacheSize;
  FNearSize := DefaultNearCacheSize;
  SetLength(FNearCache, FNearSize);
  SetLength(FSameCache, FSameSize * 256);
  FNextSlot := 0;
end;

constructor TAddressCache.Create(const ANearSize, ASameSize: Byte);
begin
  FSameSize := ASameSize;
  FNearSize := ANearSize;
  SetLength(FNearCache, FNearSize);
  SetLength(FSameCache, FSameSize * 256);
  FNextSlot := 0;
end;

function TAddressCache.DecodeAddress(const here: Int64; const mode: Byte; const AInputStream: TByteBuffer): Int64;
var
  start, decoded: Int64;
  encoded: Integer;
begin
  start := AInputStream.Position;
  if (here < 0) then
  begin
    Result := Int64(TVCDiffResult.ERRROR);
    Exit;
  end;

  if(not AInputStream.CanRead) then
  begin
    Result := Int64(TVCDiffResult.EOD);
    Exit;
  end;

  if (IsSameMode(mode)) then
  begin
    decoded := DecodeSameAddress(mode, AInputStream.ReadByte);
  end
  else
  begin
    encoded := TVarIntBE.ParseInt32(AInputStream);

    if (encoded = Integer(TVCDiffResult.ERRROR)) then
    begin
      Result := encoded;
      Exit;
    end
    else
      if (encoded = Integer(TVCDiffResult.EOD)) then
      begin
        AInputStream.Position := start;
        Result := encoded;
        Exit;
      end;

    if (IsSelfMode(mode)) then
      decoded := DecodeSelfAddress(encoded)
    else if (IsHereMode(mode)) then
      decoded := DecodeHereAddress(encoded, here)
    else if (IsNearMode(mode)) then
      decoded := DecodeNearAddress(mode, encoded)
    else
    begin
      Result := Int64(TVCDiffResult.ERRROR);
      Exit;
    end;
  end;

  if (not IsDecodedAddressValid(decoded, here)) then
  begin
    Result := Int64(TVCDiffResult.ERRROR);
    Exit;
  end;

  UpdateCache(decoded);
  Result := decoded;
end;

class function TAddressCache.DecodeHereAddress(const encoded, here: Int64): Int64;
begin
  Result := here - encoded;
end;

function TAddressCache.DecodeNearAddress(const mode: Byte; const encoded: Int64): Int64;
begin
  Result := NearAddress(mode - FirstNear) + encoded;
end;

function TAddressCache.DecodeSameAddress(const mode: Byte; const encoded: Int64): Int64;
begin
  Result := SameAddress(((mode - FirstSame) * 256) + encoded);
end;

class function TAddressCache.DecodeSelfAddress(const encoded: Int64): Int64;
begin
  Result := encoded;
end;

class function TAddressCache.DefaultLast: Byte;
begin
  Result := Byte(TVCDiffModes.FIRST) + DefaultNearCacheSize + DefaultSameCacheSize - 1;
end;

function TAddressCache.EncodeAddress(const address, here: Int64; var encoded: Int64): Byte;
var
  pos: Integer;
  bestMode: Byte;
  bestEncoded, hereEncoded, nearEncoded: Int64;
begin

  if (address < 0) then
  begin
    encoded := 0;
    Result := 0;
    Exit;
  end;

  if (address >= here) then
  begin
    encoded := 0;
    Result := 0;
    Exit;
  end;

  if (FSameSize > 0) then
  begin
    pos := Integer(address mod (FSameSize * 256));
    if (SameAddress(pos) = address) then
    begin
      UpdateCache(address);
      encoded := (pos mod 256);
      Result := Byte(FirstSame + (pos div 256));
      Exit;
    end;
  end;

  bestMode := Byte(TVCDiffModes.SELF);
  bestEncoded := address;

  hereEncoded := here - address;
  if (hereEncoded < bestEncoded) then
  begin
    bestMode := Byte(TVCDiffModes.HERE);
    bestEncoded := hereEncoded;
  end;

  for var i := 0 to FNearSize-1 do
  begin
    nearEncoded := address - NearAddress(i);
    if ((nearEncoded >= 0) and (nearEncoded < bestEncoded)) then
    begin
      bestMode := Byte(FirstNear + i);
      bestEncoded := nearEncoded;
    end;
  end;

  UpdateCache(address);
  encoded := bestEncoded;
  Result := bestMode;
end;

function TAddressCache.GetFirstNear: Byte;
begin
  Result := Byte(TVCDiffModes.FIRST);
end;

function TAddressCache.GetFirstSame: Byte;
begin
  Result := Byte(TVCDiffModes.FIRST) + FNearSize;
end;

function TAddressCache.GetLast: Byte;
begin
  Result := Byte(FirstSame + FSameSize - 1);
end;

function TAddressCache.IsDecodedAddressValid(const decoded, here: Int64): Boolean;
begin
  Result := (decoded >= 0) and (decoded < here);
end;

class function TAddressCache.IsHereMode(const mode: Byte): Boolean;
begin
  Result := mode = Byte(TVCDiffModes.HERE);
end;

function TAddressCache.IsNearMode(const mode: Byte): Boolean;
begin
  Result := (mode >= FirstNear) and (mode < FirstSame);
end;

function TAddressCache.IsSameMode(const mode: Byte): Boolean;
begin
  Result := (mode >= FirstSame) and (mode <= Last);
end;

class function TAddressCache.IsSelfMode(const mode: Byte): Boolean;
begin
  Result := mode = Byte(TVCDiffModes.SELF);
end;

function TAddressCache.NearAddress(const pos: Integer): Int64;
begin
  Result := FNearCache[pos];
end;

function TAddressCache.SameAddress(const pos: Integer): Int64;
begin
  Result := FSameCache[pos];
end;

procedure TAddressCache.UpdateCache(const address: Int64);
begin
  if (FNearSize > 0) then
  begin
    FNearCache[FNextSlot] := address;
    FnextSlot := (FNextSlot + 1) mod FNearSize;
  end;

  if (FSameSize > 0) then
  begin
    FSameCache[Integer(address mod (sameSize * 256))] := address;
  end;
end;

function TAddressCache.WriteAddressAsVarint(const mode: Byte): Boolean;
begin
  Result := not IsSameMode(mode);
end;

end.
