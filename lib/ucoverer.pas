Unit ucoverer;

{$MODE objfpc}{$H+}

Interface

Uses
 Classes, SysUtils;

Function InitProject(Const Projectsettings: String): Boolean;
Procedure FinalizeProject();

Function CurrentProjectsettings: String;

Procedure EnterMethod(Const aUnint, aName: String);
Procedure LeaveMethod();

Implementation

// TODO (Future): Die aktuelle Event-Erfassung ist auf einen einzelnen
// Ausfuehrungs-Thread ausgelegt. Fuer Multithreading muessen pro Event
// mindestens eine Thread-ID sowie thread-sichere Schreibzugriffe erfasst
// werden, damit Enter/Leave-Zuordnungen eindeutig rekonstruierbar bleiben.

Uses
 IniFiles,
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
  NowTimeSpec: TTimeSpec;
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
  If clock_gettime(CLOCK_MONOTONIC, @NowTimeSpec) = 0 Then Begin
    Result := (Int64(NowTimeSpec.tv_sec) * 1000000) +
      (Int64(NowTimeSpec.tv_nsec) Div 1000);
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

  // Vollstaendiger Reset fuer einen neuen Messlauf.
  SetLength(FMethodCalls, 0);
  FCallCount := 0;
  FStartMicroseconds := CurrentMicroseconds;

  // Emuliere einen globalen Anwendungsstart als erste Enter-Markierung.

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

  // Emulierten Application-Start sauber schliessen.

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

Function InitProject(Const Projectsettings: String): Boolean;
Begin
  Result := Assigned(Coverer) And Coverer.InitProject(Projectsettings);
End;

Procedure FinalizeProject();
Begin
  If Assigned(Coverer) Then
    Coverer.FinalizeProject();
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

