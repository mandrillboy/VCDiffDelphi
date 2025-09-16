unit VCDiff.Shared.ByteBuffer;

interface
uses
  System.Classes, System.SysUtils, System.Math, VCDiff.Shared.IByteBuffer;

type
  TByteBuffer = class(TInterfacedObject, IByteBuffer)
  private
    FBytes: TBytes;
    FSize: Integer;
    FOffset: Int64;
  public
    constructor Create(const ABytes: TBytes); virtual;

    function GetPosition: Int64;
    procedure SetPosition(const Value: Int64);
    function Size: Int64;
    function CanRead: Boolean;

    function ReadBytes(const Len: Integer): TBytes;
    function ReadByte: Byte;
    function PeekBytes(const Len: Integer): TBytes;
    function PeekByte: Byte;
    procedure Skip(const Len: Integer);
    procedure Next;
    procedure BufferAll;

    procedure Dispose;

    property Position: Int64 read GetPosition write SetPosition;
  end;

implementation

{ TByteBuffer }

procedure TByteBuffer.BufferAll;
begin
  // not implemented in this one
  // since it already contains the full buffered data
end;

function TByteBuffer.CanRead: Boolean;
begin
  Result := FOffset < FSize;
end;

constructor TByteBuffer.Create(const ABytes: TBytes);
begin
  FOffset := 0;
  FBytes := ABytes;
  FSize := Length(FBytes);
end;

procedure TByteBuffer.Dispose;
begin
  SetLength(FBytes, 0);
end;

function TByteBuffer.GetPosition: Int64;
begin
  Result := FOffset;
end;

function TByteBuffer.Size: Int64;
begin
  Result := FSize;
end;

procedure TByteBuffer.Next;
begin
  FOffset := FOffset + 1;
end;

function TByteBuffer.PeekByte: Byte;
begin
  if (FOffset >= FSize) then raise Exception.Create('"Trying to read past End of Buffer');
  Result := FBytes[FOffset];
end;

function TByteBuffer.PeekBytes(const Len: Integer): TBytes;
var
  limit, realLen, cc: Integer;
  rbuff: TBytes;
begin
  limit := Min(Length(FBytes), Integer(FOffset) + Len);

  if Integer(FOffset) + Len > Length(FBytes) then
    realLen := Length(FBytes) - Integer(FOffset)
  else
    realLen := Len;

  SetLength(rbuff, realLen);

  cc := 0;
  for var i := FOffset to limit-1 do
  begin
    rbuff[cc] := FBytes[i];
    cc := cc + 1;
  end;

  Result := rbuff;
end;

function TByteBuffer.ReadByte: Byte;
begin
  if (FOffset >= Size) then raise Exception.Create('Trying to read past End of Buffer');
  Result := FBytes[FOffset];
  FOffset := FOffset + 1;
end;

function TByteBuffer.ReadBytes(const Len: Integer): TBytes;
var
  limit, realLen, cc: Integer;
  rbuff: TBytes;
begin
  limit := Min(Length(FBytes), Integer(FOffset) + Len);

  if Integer(FOffset) + Len > Length(FBytes) then
    realLen := Length(FBytes) - Integer(FOffset)
  else
    realLen := Len;

  SetLength(rbuff, realLen);

  cc := 0;
  for var i := FOffset to limit-1 do
  begin
    rbuff[cc] := FBytes[i];
    cc := cc + 1;
  end;

  FOffset := FOffset + Len;
  Result := rbuff;
end;

procedure TByteBuffer.SetPosition(const Value: Int64);
begin
  if (Value > Length(FBytes)) or (Value < 0) then Exit;
  FOffset := Value;
end;

procedure TByteBuffer.Skip(const Len: Integer);
begin
  FOffset := FOffset + len;
end;

end.
