unit VCDiff.Shared.ByteStreamReader;

interface
uses
  System.Classes, System.SysUtils, System.Math, VCDiff.Shared.IByteBuffer;

type
  TByteStreamReader = class(TInterfacedObject, IByteBuffer)
  private
    FBuffer: TStream;
    FLastLenRead: Integer;
    FReadAll: Boolean;
    FInternalBuffer: TBytes;
    FOffset: Int64;
  public
    constructor Create(const AStream: TStream); virtual;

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

    property Position: Int64 read GetPosition write SetPosition;
  end;

implementation

{ TByteStreamReader }

procedure TByteStreamReader.BufferAll;
begin
  if (FReadAll) then Exit;

  FOffset := 0;
  SetLength(FInternalBuffer, FBuffer.Size);

  FBuffer.Position := 0;
  FBuffer.ReadData(FInternalBuffer, FBuffer.Size);

  FReadAll := True;
end;

function TByteStreamReader.CanRead: Boolean;
begin
  if (FReadAll) then
    Result := FOffset < Length(FInternalBuffer)
  else
    Result := FBuffer.Position < FBuffer.Size;
end;

constructor TByteStreamReader.Create(const AStream: TStream);
begin
  FBuffer := AStream;
end;

function TByteStreamReader.GetPosition: Int64;
begin
  if (FReadAll) then
    Result := FOffset
  else
    Result := FBuffer.Position;
end;

function TByteStreamReader.Size: Int64;
begin
  if (FReadAll) then
    Result := Length(FInternalBuffer)
  else
    Result := FBuffer.Size;
end;

procedure TByteStreamReader.Next;
begin
  FBuffer.Position := FBuffer.Position + 1;
end;

function TByteStreamReader.PeekByte: Byte;
var
  LastPos: Int64;
begin
  if (not CanRead) then raise Exception.Create('Trying to read past end of buffer');

  if (FReadAll) then
  begin
    Result := FInternalBuffer[Integer(FOffset)];
    Exit;
  end;

  LastPos := FBuffer.Position;
  Result := ReadByte;
  FBuffer.Position := LastPos;
end;

function TByteStreamReader.PeekBytes(const Len: Integer): TBytes;
var
  Limit, RealLen, rcc, ActualRead: Integer;
  RBuff, Buf, ActualData: TBytes;
  OldPos: Int64;
begin
  if (FReadAll) then
  begin
    Limit := Min(Integer(FOffset) + Len, Length(FInternalBuffer));

    if Integer(FOffset) + Len > Length(FInternalBuffer) then
      RealLen := Length(FInternalBuffer) - Integer(FOffset)
    else
      RealLen := Len;

    SetLength(rbuff, realLen);

    rcc := 0;
    for var i := Integer(FOffset) to Limit-1 do
    begin
      rbuff[rcc] := FInternalBuffer[i];
      Inc(rcc);
    end;
    Result := rbuff;
    Exit;
  end;

  OldPos := FBuffer.Position;
  SetLength(Buf, Len);
  ActualRead := FBuffer.Read(Buf, 0, Len);

  FLastLenRead := ActualRead;
  if (ActualRead > 0) then
  begin
    if (ActualRead = Len) then
    begin
      FBuffer.Position := OldPos;
      Result := Buf;
      Exit;
    end;

    SetLength(ActualData, ActualRead);
    for var i := 0 to ActualRead-1 do
    begin
      ActualData[i] := Buf[i];
    end;

    FBuffer.Position := OldPos;
    Result := ActualData;
    Exit;
  end;

  FBuffer.Position := OldPos;
  Result := [];
end;

function TByteStreamReader.ReadByte: Byte;
begin
  if (not CanRead) then raise Exception.Create('Trying to read past end of buffer');

  if (FReadAll) then
  begin
    Result := FInternalBuffer[Integer(FOffset)];
    Inc(FOffset);
    Exit;
  end;

  var b: Byte;
  FBuffer.ReadBuffer(b, 1);
  FLastLenRead := Integer(b);

      if (FLastLenRead > -1) then
  begin
    Result := Byte(FLastLenRead);
    Exit;
  end;

  Result := 0;
end;

function TByteStreamReader.ReadBytes(const Len: Integer): TBytes;
var
  Limit, RealLen, rcc, ActualRead: Integer;
  Buf, ActualData, rbuff: TBytes;
begin
  if (FReadAll) then
  begin
    if (Integer(FOffset) + Len) > Length(FInternalBuffer) then
      Limit := Length(FInternalBuffer)
    else
      Limit := (Integer(FOffset) + Len);

    if (Integer(FOffset) + Len) > Length(FInternalBuffer) then
      RealLen := Length(FInternalBuffer) - Integer(FOffset)
    else
      RealLen := Len;

    SetLength(rbuff, RealLen);
    rcc := 0;
    for var i := Integer(FOffset) to Limit-1 do
    begin
      rbuff[rcc] := FInternalBuffer[i];
      Inc(rcc);
    end;

    FOffset := FOffset + Len;
    Result := rbuff;
    Exit;
  end;

  SetLength(Buf, Len);

  ActualRead := FBuffer.Read(Buf, 0, Len);
  FLastLenRead := ActualRead;
  if (ActualRead > 0) then
  begin
    if (ActualRead = Len) then
    begin
      Result := buf;
      Exit;
    end;

    SetLength(ActualData, ActualRead);
    for var i := 0 to ActualRead-1 do
    begin
      ActualData[i] := Buf[i];
    end;

    Result := ActualData;
    Exit;
  end;

  Result := [];
end;

procedure TByteStreamReader.SetPosition(const Value: Int64);
begin
  if (FReadAll) then
  begin
    if (Value >= 0) then
      FOffset := Value;
  end;

  if (Value >= 0) then
    FBuffer.Position := Value;
end;

procedure TByteStreamReader.Skip(const Len: Integer);
begin
  FBuffer.Position := FBuffer.Position + Len;
end;

end.
