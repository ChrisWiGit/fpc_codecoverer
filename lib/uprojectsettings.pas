(******************************************************************************)
(*                                                                            *)
(* Author      : Uwe Schächterle (Corpsman)                                   *)
(*                                                                            *)
(* This file is part of CodeCoverrer                                          *)
(*                                                                            *)
(*  See the file license.md, located under:                                   *)
(*  https://github.com/PascalCorpsman/Software_Licenses/blob/main/license.md  *)
(*  for details about the license.                                            *)
(*                                                                            *)
(*               It is not allowed to change or remove this text from any     *)
(*               source file of the project.                                  *)
(*                                                                            *)
(******************************************************************************)
Unit uprojectsettings;

{$MODE objfpc}{$H+}

Interface

Uses
  Classes, SysUtils, IniFiles;

Type
  TKnownMethod = Record
    UnitName: String;
    MethodName: String;
  End;

  TKnownMethodArray = Array Of TKnownMethod;

  TProjectSettings = Class
  private
    FMethods: TKnownMethodArray;
    Function FindMethod(Const AUnitName, AMethodName: String): Integer;
  public
    Constructor Create;
    Destructor Destroy; Override;
    Procedure LoadFromFile(Const AFileName: String);
    Procedure SaveToFile(Const AFileName: String);
    Procedure ClearKnownMethods;
    Procedure AddKnownMethod(Const AUnitName, AMethodName: String);
    Function GetMethodCount: Integer;
    Function GetMethod(AIndex: Integer): TKnownMethod;
  End;

Implementation

Constructor TProjectSettings.Create;
Begin
  Inherited Create;
  SetLength(FMethods, 0);
End;

Destructor TProjectSettings.Destroy;
Begin
  SetLength(FMethods, 0);
  Inherited Destroy;
End;

Function TProjectSettings.FindMethod(Const AUnitName, AMethodName: String): Integer;
Var
  i: Integer;
Begin
  Result := -1;
  For i := 0 To Length(FMethods) - 1 Do Begin
    If (LowerCase(FMethods[i].UnitName) = LowerCase(AUnitName)) And
       (LowerCase(FMethods[i].MethodName) = LowerCase(AMethodName)) Then Begin
      Result := i;
      Exit;
    End;
  End;
End;

Procedure TProjectSettings.LoadFromFile(Const AFileName: String);
Var
  Ini: TIniFile;
  i: Integer;
  MethodCount: Integer;
  aMethodName: String;
  aUnitName: String;
Begin
  ClearKnownMethods;

  If Not FileExists(AFileName) Then
    Exit;

  Ini := TIniFile.Create(AFileName);
  Try
    MethodCount := Ini.ReadInteger('KnownMetods', 'Count', 0);
    If MethodCount < 0 Then
      MethodCount := 0;

    For i := 0 To MethodCount - 1 Do Begin
      aMethodName := Trim(Ini.ReadString('KnownMetods', 'Method' + IntToStr(i) + 'Name', ''));
      aUnitName := Trim(Ini.ReadString('KnownMetods', 'Method' + IntToStr(i) + 'Unit', ''));
      If (aMethodName <> '') And (aUnitName <> '') Then
        AddKnownMethod(aUnitName, aMethodName);
    End;
  Finally
    Ini.Free;
  End;
End;

Procedure TProjectSettings.SaveToFile(Const AFileName: String);
Var
  Ini: TIniFile;
  i: Integer;
Begin
  Ini := TIniFile.Create(AFileName);
  Try
    Ini.EraseSection('KnownMetods');
    Ini.WriteInteger('KnownMetods', 'Count', Length(FMethods));

    For i := 0 To Length(FMethods) - 1 Do Begin
      Ini.WriteString('KnownMetods', 'Method' + IntToStr(i) + 'Name', FMethods[i].MethodName);
      Ini.WriteString('KnownMetods', 'Method' + IntToStr(i) + 'Unit', FMethods[i].UnitName);
    End;
    Ini.UpdateFile;
  Finally
    Ini.Free;
  End;
End;

Procedure TProjectSettings.ClearKnownMethods;
Begin
  SetLength(FMethods, 0);
End;

Procedure TProjectSettings.AddKnownMethod(Const AUnitName, AMethodName: String);
Var
  Index: Integer;
Begin
  Index := FindMethod(AUnitName, AMethodName);
  If Index = -1 Then Begin
    SetLength(FMethods, Length(FMethods) + 1);
    FMethods[Length(FMethods) - 1].UnitName := AUnitName;
    FMethods[Length(FMethods) - 1].MethodName := AMethodName;
  End;
End;

Function TProjectSettings.GetMethodCount: Integer;
Begin
  Result := Length(FMethods);
End;

Function TProjectSettings.GetMethod(AIndex: Integer): TKnownMethod;
Begin
  If (AIndex >= 0) And (AIndex < Length(FMethods)) Then
    Result := FMethods[AIndex]
  Else Begin
    Result.UnitName := '';
    Result.MethodName := '';
  End;
End;

End.
