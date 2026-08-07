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
Unit ucoverer;

{$MODE objfpc}{$H+}

Interface

Uses
 Classes, SysUtils;

Function InitProject(Const Projectsettings: String): Boolean;
Procedure FinalizeProject();
// WARNING: This function is only meaningful/permitted for unit tests and must
// always be called in the very last test, otherwise the coverage is incorrect.
Function GetLiveCoverage: Single;

Function CurrentProjectsettings: String;

Procedure EnterMethod(Const aUnint, aName: String);
Procedure LeaveMethod();

Implementation

// TODO (Future): The current event collection is designed for a single
// execution thread. For multithreading, at least a thread ID per event
// and thread-safe write access must be captured so that Enter/Leave
// assignments remain uniquely reconstructable.

Uses
 IniFiles,
 uprojectsettings,
{$IFDEF Windows}
 Windows
{$ENDIF}
{$IFDEF Unix}
 BaseUnix, Unix
{$ENDIF}
 ;

Type
  TMethodeCall = Record
    UnitName: String;
    MethodName: String;
    ElapsedMicroseconds: Int64;
    IsEnter: Boolean;
  End;

Const
  BLOCKSIZE = 1024;

Type
  TCoverer = Class
  private
    FProjectsettings: String;
    FMethodCalls: Array Of TMethodeCall;
    FCallCount: Integer;
    FStartMicroseconds: Int64;
    Procedure EnsureMethodCallCapacity;
    Function CurrentMicroseconds: Int64;
    Function ElapsedMicrosecondsSinceInit: Int64;
  public
    Function InitProject(Const Projectsettings: String): Boolean;
    Procedure FinalizeProject;
    Function GetLiveCoverage: Single;
    Procedure EnterMethod(Const aUnint, aName: String);
    Procedure LeaveMethod();
    Property CurrentProjectsettings: String read FProjectsettings;
  End;

Var
  Coverer: TCoverer;

Procedure TCoverer.EnsureMethodCallCapacity;
Var
  NewSize: Integer;
Begin
  If FCallCount < Length(FMethodCalls) Then
    Exit;

  NewSize := Length(FMethodCalls) + BLOCKSIZE;
  SetLength(FMethodCalls, NewSize);
End;

Function TCoverer.ElapsedMicrosecondsSinceInit: Int64;
Var
  CurrentMicros: Int64;
Begin
  CurrentMicros := CurrentMicroseconds;
  If CurrentMicros >= FStartMicroseconds Then
    Result := CurrentMicros - FStartMicroseconds
  Else
    Result := 0;
End;

Function TCoverer.CurrentMicroseconds: Int64;
Var
{$IFDEF Windows}
  Counter: Int64;
  Frequency: Int64;
{$ENDIF}
{$IFDEF Unix}
  NowTimeVal: TTimeVal;
{$ENDIF}
Begin
{$IFDEF Windows}
  If QueryPerformanceFrequency(Frequency) And (Frequency > 0) And
    QueryPerformanceCounter(Counter) Then Begin
    Result := (Counter * 1000000) Div Frequency;
    Exit;
  End;
{$ENDIF}

{$IFDEF Unix}
  // FPC/Linux-kompatibler Mikrosekunden-Zeitstempel.
  If fpgettimeofday(@NowTimeVal, Nil) = 0 Then Begin
    Result := (Int64(NowTimeVal.tv_sec) * 1000000) +
      Int64(NowTimeVal.tv_usec);
    Exit;
  End;
{$ENDIF}

  // Letzter Fallback mit Millisekundenauflosung.
  Result := Int64(GetTickCount64) * 1000;
End;

Function TCoverer.InitProject(Const Projectsettings: String): Boolean;
Begin
  Result := False;
  If Trim(Projectsettings) = '' Then Begin
    WriteLn('Error: Projectsettings file is empty.');
    Exit;
  End;

  FProjectsettings := ExpandFileName(Projectsettings);

  // Complete reset for a new measurement run.
  SetLength(FMethodCalls, 0);
  FCallCount := 0;
  FStartMicroseconds := CurrentMicroseconds;

  // Emulate a global application start as the first enter marker.

  Result := True;
End;

Procedure TCoverer.EnterMethod(Const aUnint, aName: String);
Begin
  EnsureMethodCallCapacity;

  FMethodCalls[FCallCount].UnitName := aUnint;
  FMethodCalls[FCallCount].MethodName := aName;
  FMethodCalls[FCallCount].ElapsedMicroseconds := ElapsedMicrosecondsSinceInit;
  FMethodCalls[FCallCount].IsEnter := True;
  Inc(FCallCount);
End;

Procedure TCoverer.LeaveMethod();
Begin
  EnsureMethodCallCapacity;

  FMethodCalls[FCallCount].UnitName := '';
  FMethodCalls[FCallCount].MethodName := '';
  FMethodCalls[FCallCount].ElapsedMicroseconds := ElapsedMicrosecondsSinceInit;
  FMethodCalls[FCallCount].IsEnter := False;
  Inc(FCallCount);
End;

Procedure TCoverer.FinalizeProject;
Var
  Ini: TIniFile;
  i: Integer;
  KeyPrefix: String;
Begin
  If Trim(FProjectsettings) = '' Then
    Exit;

  // Clean up the emulated application start.

  Ini := TIniFile.Create(FProjectsettings);
  Try
    Ini.EraseSection('MethodCalls');
    Ini.WriteInteger('MethodCalls', 'Count', FCallCount);

    For i := 0 To FCallCount - 1 Do Begin
      KeyPrefix := 'Call' + IntToStr(i);
      Ini.WriteString('MethodCalls', KeyPrefix + 'Unit', FMethodCalls[i].UnitName);
      Ini.WriteString('MethodCalls', KeyPrefix + 'Name', FMethodCalls[i].MethodName);
      Ini.WriteInt64('MethodCalls', KeyPrefix + 'TimeMicroseconds',
        FMethodCalls[i].ElapsedMicroseconds);
      Ini.WriteBool('MethodCalls', KeyPrefix + 'IsEnter', FMethodCalls[i].IsEnter);
    End;

    Ini.UpdateFile;
  Finally
    Ini.Free;
  End;
End;

Function TCoverer.GetLiveCoverage: Single;
Var
  ProjectSettings: TProjectSettings;
  KnownCount: Integer;
  CoveredCount: Integer;
  i, j: Integer;
  KnownMethod: TKnownMethod;
  Covered: Array Of Boolean;
Begin
  Result := 0.0;

  If (Trim(FProjectsettings) = '') Or (Not FileExists(FProjectsettings)) Then
    Exit;

  ProjectSettings := TProjectSettings.Create;
  Try
    ProjectSettings.LoadFromFile(FProjectsettings);
    KnownCount := ProjectSettings.GetMethodCount;
    If KnownCount <= 0 Then
      Exit;

    SetLength(Covered, KnownCount);
    CoveredCount := 0;

    For i := 0 To FCallCount - 1 Do Begin
      If (Not FMethodCalls[i].IsEnter) Or
        (Trim(FMethodCalls[i].UnitName) = '') Or
        (Trim(FMethodCalls[i].MethodName) = '') Then
        Continue;

      For j := 0 To KnownCount - 1 Do Begin
        If Covered[j] Then
          Continue;

        KnownMethod := ProjectSettings.GetMethod(j);
        If SameText(KnownMethod.UnitName, FMethodCalls[i].UnitName) And
          SameText(KnownMethod.MethodName, FMethodCalls[i].MethodName) Then Begin
          Covered[j] := True;
          Inc(CoveredCount);
          Break;
        End;
      End;

      If CoveredCount >= KnownCount Then
        Break;
    End;

    Result := CoveredCount / KnownCount;
  Finally
    SetLength(Covered, 0);
    ProjectSettings.Free;
  End;
End;

Function InitProject(Const Projectsettings: String): Boolean;
Begin
  Result := Assigned(Coverer) And Coverer.InitProject(Projectsettings);
End;

Procedure FinalizeProject();
Begin
  If Assigned(Coverer) Then
    Coverer.FinalizeProject();
End;

Function GetLiveCoverage: Single;
Begin
  If Assigned(Coverer) Then
    Result := Coverer.GetLiveCoverage
  Else
    Result := 0.0;
End;

Function CurrentProjectsettings: String;
Begin
  If Assigned(Coverer) Then
    Result := Coverer.CurrentProjectsettings
  Else
    Result := '';
End;

Procedure EnterMethod(Const aUnint, aName: String);
Begin
  If Assigned(Coverer) Then
    Coverer.EnterMethod(aUnint, aName);
End;

Procedure LeaveMethod();
Begin
  If Assigned(Coverer) Then
    Coverer.LeaveMethod();
End;

Initialization
  Coverer := TCoverer.Create;

Finalization
  FreeAndNil(Coverer);

End.

