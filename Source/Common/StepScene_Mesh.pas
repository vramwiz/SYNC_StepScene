unit StepScene_Mesh;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// ワールド座標の三角形を組み立てる。X は右、Y は上、Z は階段の上り方向。

interface

type
  TVec3 = record
    X, Y, Z: Single;
  end;
  TSceneTriangle = record
    Vertices: array[0..2] of TVec3;
    Color: Cardinal; // 固定光源で陰影を付けた $RRGGBB
    CullBack: Boolean;
    Emission: Byte;
    LampLight: array[0..2] of Byte;
  end;
  TSceneMesh = TArray<TSceneTriangle>;
  TMeshBuilder = record
  private
    FTriangles: TSceneMesh;
    FCount: Integer;
  public
    Emission: Byte;  // 追加する面の発光量。通常の材質では 0。
    procedure Triangle(const A, B, C: TVec3; Color: Cardinal;
      Lit: Boolean = True; CullBack: Boolean = False);
    procedure Quad(const A, B, C, D: TVec3; Color: Cardinal;
      Lit: Boolean = True; CullBack: Boolean = False);
    procedure Box(const A, B: TVec3; Color: Cardinal);
    procedure Tube(const A, B: TVec3; RadiusA, RadiusB: Single; Sides: Integer;
      Color: Cardinal);
    procedure Ellipsoid(const Center, Radii: TVec3; Sides, Bands: Integer;
      Color: Cardinal);
    // 所有権を呼出側へ渡し、次のメッシュを収集できる状態にする。
    function Finish: TSceneMesh;
  end;

function Vec(X, Y, Z: Single): TVec3; inline;
function Add(const A, B: TVec3): TVec3; inline;
function Subtract(const A, B: TVec3): TVec3; inline;
function Scale(const A: TVec3; Factor: Single): TVec3; inline;
function Dot(const A, B: TVec3): Single; inline;
function Cross(const A, B: TVec3): TVec3; inline;
function Normalize(const A: TVec3): TVec3;
function MixColor(A, B: Cardinal; Amount: Single): Cardinal;
function Shade(Color: Cardinal; Factor: Single): Cardinal;
// 添字から独立した乱数。前後の生成順や設定個数の増減に依存しない。
function Random01(Seed, Index, Channel: Integer): Single;

implementation

uses System.Math;

function Vec(X, Y, Z: Single): TVec3;
begin
  Result.X := X;
  Result.Y := Y;
  Result.Z := Z;
end;

function Add(const A, B: TVec3): TVec3;
begin
  Result := Vec(A.X + B.X, A.Y + B.Y, A.Z + B.Z);
end;

function Subtract(const A, B: TVec3): TVec3;
begin
  Result := Vec(A.X - B.X, A.Y - B.Y, A.Z - B.Z);
end;

function Scale(const A: TVec3; Factor: Single): TVec3;
begin
  Result := Vec(A.X * Factor, A.Y * Factor, A.Z * Factor);
end;

function Dot(const A, B: TVec3): Single;
begin
  Result := A.X * B.X + A.Y * B.Y + A.Z * B.Z;
end;

function Cross(const A, B: TVec3): TVec3;
begin
  Result := Vec(A.Y * B.Z - A.Z * B.Y, A.Z * B.X - A.X * B.Z,
    A.X * B.Y - A.Y * B.X);
end;

function Normalize(const A: TVec3): TVec3;
var
  L: Single;
begin
  L := Dot(A, A);
  if L > 0 then Result := Scale(A, 1 / Sqrt(L))
  else Result := A;
end;

function MixColor(A, B: Cardinal; Amount: Single): Cardinal;
var
  R, G, Bl: Cardinal;
begin
  R := Round((A shr 16) * (1 - Amount) + (B shr 16) * Amount);
  G := Round(((A shr 8) and 255) * (1 - Amount) + ((B shr 8) and 255) * Amount);
  Bl := Round((A and 255) * (1 - Amount) + (B and 255) * Amount);
  Result := (R shl 16) or (G shl 8) or Bl;
end;

function Shade(Color: Cardinal; Factor: Single): Cardinal;
var
  R, G, B: Cardinal;
begin
  R := Min(255, Round((Color shr 16) * Factor));
  G := Min(255, Round(((Color shr 8) and 255) * Factor));
  B := Min(255, Round((Color and 255) * Factor));
  Result := (R shl 16) or (G shl 8) or B;
end;

function Random01(Seed, Index, Channel: Integer): Single;
var
  H: UInt64;
begin
  H := (UInt64(Seed) * 374761393 + UInt64(Index) * 668265263 +
    UInt64(Channel) * 2246822519) and $FFFFFFFF;
  H := ((H xor (H shr 13)) * 1274126177) and $FFFFFFFF;
  H := H xor (H shr 16);
  Result := (H and $FFFFFF) / 16777216.0;
end;

procedure TMeshBuilder.Triangle(const A, B, C: TVec3; Color: Cardinal; Lit, CullBack: Boolean);
var
  Face: ^TSceneTriangle;
  N: TVec3;
  Light: Single;
begin
  N := Cross(Subtract(B, A), Subtract(C, A));
  if Dot(N, N) < 1E-13 then Exit;
  if FCount = Length(FTriangles) then
    SetLength(FTriangles, Max(128, 2 * FCount));
  Face := @FTriangles[FCount];
  Face^.Vertices[0] := A;
  Face^.Vertices[1] := B;
  Face^.Vertices[2] := C;
  if Lit then
  begin
    N := Normalize(N);
    Light := Max(0, -0.47 * N.X + 0.80 * N.Y - 0.37 * N.Z);
    Color := Shade(Color, 0.69 + 0.34 * Light);
  end;
  Face^.Color := Color;
  Face^.CullBack := CullBack;
  Face^.Emission := Emission;
  Inc(FCount);
end;

procedure TMeshBuilder.Quad(const A, B, C, D: TVec3; Color: Cardinal; Lit, CullBack: Boolean);
begin
  Triangle(A, B, C, Color, Lit, CullBack);
  Triangle(A, C, D, Color, Lit, CullBack);
end;

procedure TMeshBuilder.Box(const A, B: TVec3; Color: Cardinal);
var
  P: array[0..7] of TVec3;
begin
  P[0] := A;
  P[1] := Vec(B.X, A.Y, A.Z);
  P[2] := Vec(B.X, A.Y, B.Z);
  P[3] := Vec(A.X, A.Y, B.Z);
  P[4] := Vec(A.X, B.Y, A.Z);
  P[5] := Vec(B.X, B.Y, A.Z);
  P[6] := B;
  P[7] := Vec(A.X, B.Y, B.Z);
  Quad(P[0], P[4], P[5], P[1], Color, True, True);
  Quad(P[1], P[5], P[6], P[2], Color, True, True);
  Quad(P[2], P[6], P[7], P[3], Color, True, True);
  Quad(P[3], P[7], P[4], P[0], Color, True, True);
  Quad(P[4], P[7], P[6], P[5], Color, True, True);
  Quad(P[0], P[1], P[2], P[3], Color, True, True);
end;

procedure TMeshBuilder.Tube(const A, B: TVec3; RadiusA, RadiusB: Single;
  Sides: Integer; Color: Cardinal);
var
  Axis, U, V, R0, R1, A0, A1, B0, B1: TVec3;
  I: Integer;
  S, C: Double;
begin
  Axis := Normalize(Subtract(B, A));
  if Abs(Axis.Y) < 0.95 then U := Normalize(Cross(Vec(0, 1, 0), Axis))
  else U := Normalize(Cross(Vec(0, 0, 1), Axis));
  V := Cross(Axis, U);
  R0 := U;
  for I := 1 to Sides do
  begin
    SinCos(2 * Pi * I / Sides, S, C);
    R1 := Add(Scale(U, C), Scale(V, S));
    A0 := Add(A, Scale(R0, RadiusA));
    A1 := Add(A, Scale(R1, RadiusA));
    B0 := Add(B, Scale(R0, RadiusB));
    B1 := Add(B, Scale(R1, RadiusB));
    Quad(A0, A1, B1, B0, Color, True, True);
    Triangle(A, A1, A0, Color, True, True);
    Triangle(B, B0, B1, Color, True, True);
    R0 := R1;
  end;
end;

procedure TMeshBuilder.Ellipsoid(const Center, Radii: TVec3; Sides, Bands: Integer;
  Color: Cardinal);
var
  I, J: Integer;
  A, B, C, D: TVec3;

  function RingPoint(Col, Row: Integer): TVec3;
  var
    S, C, Height, Radius: Double;
  begin
    SinCos(2 * Pi * Col / Sides + (Row mod 2) * Pi / Sides, S, C);
    SinCos(-Pi / 2 + Pi * Row / Bands, Height, Radius);
    Result := Vec(Center.X + Radii.X * Radius * C,
      Center.Y + Radii.Y * Height, Center.Z + Radii.Z * Radius * S);
  end;

begin
  for J := 0 to Bands - 1 do
    for I := 0 to Sides - 1 do
    begin
      A := RingPoint(I, J);
      B := RingPoint(I + 1, J);
      C := RingPoint(I + 1, J + 1);
      D := RingPoint(I, J + 1);
      Quad(B, A, D, C, Color, True, True);
    end;
end;

function TMeshBuilder.Finish: TSceneMesh;
begin
  SetLength(FTriangles, FCount);
  Result := FTriangles;
  FTriangles := nil;
  FCount := 0;
  Emission := 0;
end;

end.
