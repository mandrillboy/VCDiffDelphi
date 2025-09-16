unit VCDiff.Shared.Adler32;

interface
uses
  System.Types, System.SysUtils;

type
  TAdler32 = class
  private
    // Zlib implementation of the Adler32 Hash
    const BASE: Cardinal = 65521;
    const NMAX: Cardinal = 5552;

    class procedure DO1(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal); static;
    class procedure DO2(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal); static;
    class procedure DO4(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal); static;
    class procedure DO8(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal); static;
    class procedure DO16(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal); static;
  public
    class function Combine(adler1, adler2, len: Cardinal): Cardinal; static;
    class function Hash(adler: Cardinal; const Buff: TBytes): Cardinal; static;
  end;

implementation

{ TAdler32 }

class function TAdler32.Combine(adler1, adler2, len: Cardinal): Cardinal;
var
  sum1, sum2, rem: Cardinal;
begin
//  sum1 := 0;
//  sum2 := 0;
//  rem := 0;

  rem := Cardinal(len mod BASE);
  sum1 := adler1 and $ffff;
  sum2 := rem * sum1;
  sum2 := sum2 mod BASE;
  sum1 := sum1 + ((adler2 and $ffff) + BASE - 1);
  sum2 := sum2 + (((adler1 shr 16) and $ffff) + ((adler2 shr 16) and $ffff) + BASE - rem);
  if (sum1 >= BASE) then sum1 := sum1 - BASE;
  if (sum1 >= BASE) then sum1 := sum1 - BASE;
  if (sum2 >= (BASE shl 1)) then sum2 := sum2 - (BASE shl 1);
  if (sum2 >= BASE) then sum2 := sum2 - BASE;
  Result := sum1 or (sum2 shl 16);
end;

class procedure TAdler32.DO1(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal);
begin
  adler := adler + buff[i];
  sum := sum + adler;
  ald := adler;
  s := sum;
end;

class procedure TAdler32.DO16(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal);
begin
  DO8(adler, sum, buff, 0 + i, ald, s);
  DO8(ald, s, buff, 8 + i, ald, s);
end;

class procedure TAdler32.DO2(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal);
begin
  DO1(adler, sum, buff, i, ald, s);
  DO1(ald, s, buff, i + 1, ald, s);
end;

class procedure TAdler32.DO4(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal);
begin
  DO2(adler, sum, buff, i, ald, s);
  DO2(ald, s, buff, i+2, ald, s);
end;

class procedure TAdler32.DO8(adler, sum: Cardinal; buff: TBytes; i: Integer; var ald, s: Cardinal);
begin
  DO4(adler, sum, buff, i, ald, s);
  DO4(ald, s, buff, i + 4, ald, s);
end;

class function TAdler32.Hash(adler: Cardinal; const Buff: TBytes): Cardinal;
begin
  if Length(Buff) = 0 then
  begin
    Result := 1;
    Exit;
  end;

  var sum2: Cardinal := 0;
  var n: Cardinal;

  sum2 := (adler shr 16) and $ffff;
  adler := adler and $ffff;

  if (Length(Buff) = 1) then
  begin
    adler := adler + buff[0];

    if (adler >= BASE) then
    begin
      adler := adler - BASE;
    end;

    sum2 := sum2 + adler;

    if (sum2 >= BASE) then
    begin
      sum2 := sum2 - BASE;
    end;

    Result := adler or (sum2 shl 16);
    Exit;
  end;

  if (Length(buff) < 16) then
  begin
    for var i := 0 to Length(buff)-1 do
    begin
      adler := adler + buff[i];
      sum2 := sum2 + adler;
    end;

    if(adler >= BASE) then
    begin
      adler := adler - BASE;
    end;

    sum2 := sum2 mod BASE;
    Result := adler or (sum2 shl 16);
    Exit;
  end;

  var len: Cardinal := Cardinal(Length(Buff));
  var dof: Integer := 0;

  while(len >= NMAX) do
  begin
    len := len - NMAX;
    n := NMAX div 16;
    while True do
    begin
      DO16(adler, sum2, buff, dof, adler, sum2);
      dof := dof + 16;
      n := n - 1;
      if (n <= 0) then Break;
    end;

    adler := adler mod BASE;
    sum2 := sum2 mod BASE;
  end;

  if (len > 0) then
  begin
    while (len >= 16) do
    begin
      len := len - 16;
      DO16(adler, sum2, buff, dof, adler, sum2);
      dof := dof + 16;
    end;

    while (len > 0) do
    begin
      len := len - 1;

      adler := adler + buff[dof];
      dof := dof + 1;
      sum2 := sum2 + adler;
    end;

    adler := adler mod BASE;
    sum2 := sum2 mod BASE;
  end;

  Result := adler or (sum2 shl 16);
end;

end.
