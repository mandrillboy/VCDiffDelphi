unit VCDiff.Encoders.RollingHash;

interface
uses
  System.Classes, System.SysUtils;

type
  TRollingHash = class
  private
    FSize: Integer;
    FRemoveTable: TArray<UInt64>;
    FMultiplier: UInt64;

    const kMult: UInt64 = 257;
    const kBase: UInt64 = (1 shl 23);

    /// <summary>
    /// Does the MODULO operation
    /// </summary>
    /// <param name="op"></param>
    /// <returns></returns>
    class function ModBase(const op: UInt64): UInt64; static;

    /// <summary>
    /// Finds the inverse of the operation
    /// </summary>
    /// <param name="op"></param>
    /// <returns></returns>
    class function FindModBaseInverse(const op: UInt64): UInt64; static;

    /// <summary>
    /// Performs the next hash encoding step
    /// for creating the hash
    /// </summary>
    /// <param name="partialHash"></param>
    /// <param name="next"></param>
    /// <returns></returns>
    class function HashStep(const PartialHash: UInt64; const Next: Byte): UInt64; static;

    /// <summary>
    /// only hash the first two bytes if any
    /// </summary>
    /// <param name="bytes"></param>
    /// <returns></returns>
    class function HashFirstTwoBytes(const bytes: TBytes): UInt64; static;
  public
    /// <summary>
    /// Rolling Hash Constructor
    /// </summary>
    /// <param name="size">block size</param>
    constructor Create(const ASize: Integer); virtual;

    /// <summary>
    /// Generate a new hash from the bytes
    /// </summary>
    /// <param name="bytes">The bytes to generate the hash for</param>
    /// <returns></returns>
    function Hash(const ABytes: TBytes): UInt64;

    /// <summary>
    /// Rolling update for the hash
    /// First byte must be the first bytee that was used in the data
    /// that was last encoded
    /// new byte is the first byte position + Size
    /// </summary>
    /// <param name="oldHash">the original hash</param>
    /// <param name="firstByte">the original byte of the data for the first hash</param>
    /// <param name="newByte">the first byte of the new data to hash</param>
    /// <returns></returns>
    function UpdateHash(const OldHash: UInt64; const FirstByte, NewByte: Byte): UInt64;

    /// <summary>
    /// Removes the first byte from the hash
    /// </summary>
    /// <param name="hash">hash</param>
    /// <param name="first">first byte</param>
    /// <returns></returns>
    function RemoveFirstByte(const Hash: UInt64; const First: Byte): UInt64;
  end;

implementation

{ TRollingHash }

constructor TRollingHash.Create(const ASize: Integer);
var
  ByteTimes: UInt64;
begin
  FSize := ASize;
  SetLength(FRemoveTable, 256);
  FMultiplier := 1;

  for var I := 0 to ASize-2 do
  begin
    FMultiplier := ModBase(FMultiplier * kMult);
  end;

  ByteTimes := 0;
  for var I := 0 to 255 do
  begin
    FRemoveTable[i] := FindModBaseInverse(ByteTimes);
    ByteTimes := ModBase(ByteTimes + FMultiplier);
  end;
end;

class function TRollingHash.FindModBaseInverse(const op: UInt64): UInt64;
begin
  Result := ModBase(0 - op);
end;

function TRollingHash.Hash(const ABytes: TBytes): UInt64;
begin
  Result := HashFirstTwoBytes(ABytes);
  for var I := 2 to Length(ABytes)-1 do
    Result := HashStep(Result, ABytes[i]);
end;

class function TRollingHash.HashFirstTwoBytes(const bytes: TBytes): UInt64;
begin
  if (Length(bytes) = 0) then Result := 1 else
  if (Length(bytes) = 1) then Result := (bytes[0] * kMult) else
  Result := (bytes[0] * kMult) + bytes[1];
end;

class function TRollingHash.HashStep(const PartialHash: UInt64; const Next: Byte): UInt64;
begin
  Result := ModBase((PartialHash * kMult) + Next);
end;

class function TRollingHash.ModBase(const op: UInt64): UInt64;
begin
  Result := op and (kBase - 1);
end;

function TRollingHash.RemoveFirstByte(const Hash: UInt64; const First: Byte): UInt64;
begin
  Result := ModBase(Hash + FRemoveTable[First]);
end;

function TRollingHash.UpdateHash(const OldHash: UInt64; const FirstByte, NewByte: Byte): UInt64;
var
  Partial: UInt64;
begin
  Partial := RemoveFirstByte(OldHash, FirstByte);
  Result := HashStep(Partial, NewByte);
end;

end.
