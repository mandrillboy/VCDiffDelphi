unit VCDiff.Shared.VarIntBE;

interface
uses
  System.Types, System.Classes, System.SysUtils, System.Generics.Collections,
  VCDiff.Includes.Include, VCDiff.Shared.IByteBuffer, VCDiff.Shared.ByteStreamWriter;

type
  TVarIntBE = class
  public
    // Special VarIntBE class for encoding a Variable BE Integer
    const Int32Max: Integer = 5;
    const Int64Max: Integer = 9;
    const Int32MaxValue: Integer = $7FFFFFFF;
    const Int64MaxValue: Int64 = $7FFFFFFFFFFFFFFF;

    class function ParseInt32(const AInputStream: IByteBuffer): Integer; static;
    class function ParseInt64(const AInputStream: IByteBuffer): Int64; static;
    class function CalcInt32Length(Value: Integer): Integer; static;
    class function CalcInt64Length(Value: Int64): Integer; static;
    class function AppendInt32(Value: Integer; const ABuffer: TList<Byte>): Integer; overload; static;
    class function AppendInt32(Value: Integer; const AStreamOut: TByteStreamWriter): Integer; overload; static;
    class function AppendInt64(Value: Int64; const buffer: TList<Byte>): Integer; overload; static;
    class function AppendInt64(Value: Int64; const AStreamOut: TByteStreamWriter): Integer; overload; static;
    class function EncodeInt32(Value: Integer; var AStreamOut: TBytes): Integer; static;
    class function EncodeInt64(Value: Int64; var AStreamOut: TBytes): Integer; static;
  end;

implementation

{ TVarIntBE }

class function TVarIntBE.AppendInt32(Value: Integer; const ABuffer: TList<Byte>): Integer;
var
  VarInt: TBytes;
  Len, Start: Integer;
begin
  SetLength(VarInt, Int32Max);
  Len := EncodeInt32(Value, VarInt);
  Start := Int32Max - Len;
  for var i := Start to Int32Max-1 do
    ABuffer.Add(varint[i]);
  Result := Len;
end;

class function TVarIntBE.AppendInt32(Value: Integer; const AStreamOut: TByteStreamWriter): Integer;
var
  varint: TBytes;
  len, start: Integer;
begin
  SetLength(varint, int32Max);
  len := EncodeInt32(Value, varint);
  start := int32Max - len;
  for var i := start to int32Max-1 do
    AStreamOut.WriteByte(varint[i]);

  Result := len;
end;

class function TVarIntBE.AppendInt64(Value: Int64; const buffer: TList<Byte>): Integer;
var
  varint: TBytes;
  len, start: Integer;
begin
  SetLength(varint, int64Max);
  len := EncodeInt64(Value, varint);
  start := int64Max - len;
  for var i := start to int64Max-1 do
    buffer.Add(varint[i]);

  Result := len;
end;

class function TVarIntBE.AppendInt64(Value: Int64; const AStreamOut: TByteStreamWriter): Integer;
var
  varint: TBytes;
  len, start: Integer;
begin
  SetLength(varint, int64Max);
  len := EncodeInt64(Value, varint);
  start := int64Max - len;
  for var i := start to int64Max-1 do
    AStreamOut.WriteByte(varint[i]);

  Result := len;
end;

class function TVarIntBE.CalcInt32Length(Value: Integer): Integer;
begin
  Result := 0;

  if (Value < 0) then Exit;

  while True do
  begin
    Value := Value shr 7;
    Result := Result + 1;
    if (Value <= 0) then Break;
  end;
end;

class function TVarIntBE.CalcInt64Length(Value: Int64): Integer;
begin
  Result := 0;

  if (Value < 0) then Exit;

  while True do
  begin
    Value := Value shr 7;
    Result := Result + 1;
    if (Value <= 0) then Break;
  end;
end;

class function TVarIntBE.EncodeInt32(Value: Integer; var AStreamOut: TBytes): Integer;
var
  len, idx: Integer;
begin
  //v cannot be negative!
  //the buffer must be of size: int32Max
  if (Value < 0) then
  begin
    Result := 0;
    Exit;
  end;

  len := 1;
  idx := int32Max - 1;
  AStreamOut[idx] := Byte(Value and $7F);
  Dec(idx);
  Value := Value shr 7;
  while (Value > 0) do
  begin
    AStreamOut[idx] := Byte((Value and $7F) or $80);
    Dec(idx);
    Inc(len);
    Value := Value shr 7;
  end;

  Result := len;
end;

class function TVarIntBE.EncodeInt64(Value: Int64; var AStreamOut: TBytes): Integer;
var
  len, idx: Integer;
begin
  //v cannot be negative!
  //the buffer must be of size: int64Max

  if (Value < 0) then
  begin
    Result := 0;
    Exit;
  end;

  len := 1;
  idx := int64Max - 1;
  AStreamOut[idx] := Byte(Value and $7F);
  Dec(idx);
  Value := Value shr 7;
  while (Value > 0) do
  begin
    AStreamOut[idx] := Byte((Value and $7F) or $80);
    Dec(idx);
    Inc(len);
    Value := Value shr 7;
  end;

  Result := len;
end;

class function TVarIntBE.ParseInt32(const AInputStream: IByteBuffer): Integer;
begin
  Result := 0;
  while (AInputStream.CanRead) do
  begin
    Result := Result + AInputStream.PeekByte() and $7f;
    if ((AInputStream.PeekByte() and $80) = 0) then
    begin
      AInputStream.Next();
      Exit;
    end;

    if (Result > (int32MaxValue shr 7)) then
    begin
      Result := Integer(TVCDiffResult.ERRROR);
      Exit;
    end;

    Result := Result shl 7;
    AInputStream.Next();
  end;

  Result := Integer(TVCDiffResult.EOD);
end;

class function TVarIntBE.ParseInt64(const AInputStream: IByteBuffer): Int64;
begin
  Result := 0;
  while(AInputStream.CanRead) do
  begin
    Result := Result + ( Int64(AInputStream.PeekByte() and $7F));
    if ((AInputStream.PeekByte() and $80) = 0) then
    begin
      AInputStream.Next();
      Exit;
    end;

    if (Result > (int64MaxValue shr 7)) then
    begin
      Result := Int64(TVCDiffResult.ERRROR);
      Exit;
    end;

    Result := Result shl 7;
    AInputStream.Next();
  end;

  Result := Int64(TVCDiffResult.EOD);
end;

end.
