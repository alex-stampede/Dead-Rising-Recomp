#import <Foundation/Foundation.h>
#import <stdlib.h>

static NSInteger DRActiveLanguage(void) {
    const char *value = getenv("DR_GAME_LANGUAGE");
    NSInteger language = value ? atoi(value) : 1;
    return language >= 1 && language <= 6 ? language : 1;
}

static NSString *DRText(NSUInteger key) {
    static NSArray<NSArray<NSString *> *> *translations;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        translations = @[
            @[@"PC SETTINGS", @"Options", @"PC Settings…", @"Output resolution",
              @"Internal scale", @"Antialiasing", @"Game language", @"Fullscreen", @"VSync",
              @"Fix polygon lines", @"Metal performance HUD", @"Off", @"FXAA intense",
              @"Changes apply after restarting.", @"Save", @"Save and restart", @"Back",
              @"Settings saved.", @"Edit controls…", @"Show saves", @"Show logs", @"1× · smooth", @"2× · detail"],
            @[@"PC 設定", @"オプション", @"PC 設定…", @"出力解像度", @"内部解像度", @"アンチエイリアス",
              @"ゲームの言語", @"全画面", @"垂直同期", @"ポリゴン境界線を修正", @"Metal パフォーマンス HUD",
              @"オフ", @"FXAA 強", @"再起動後に反映されます。", @"保存", @"保存して再起動", @"戻る",
              @"設定を保存しました。", @"操作設定を編集…", @"セーブデータを表示", @"ログを表示", @"1× · 滑らか", @"2× · 高精細"],
            @[@"PC-EINSTELLUNGEN", @"Optionen", @"PC-Einstellungen…", @"Ausgabeauflösung",
              @"Interne Skalierung", @"Kantenglättung", @"Spielsprache", @"Vollbild", @"VSync",
              @"Polygonlinien korrigieren", @"Metal-Leistungsanzeige", @"Aus", @"FXAA stark",
              @"Änderungen gelten nach dem Neustart.", @"Speichern", @"Speichern und neu starten", @"Zurück",
              @"Einstellungen gespeichert.", @"Steuerung bearbeiten…", @"Spielstände anzeigen", @"Protokolle anzeigen",
              @"1× · flüssig", @"2× · detailliert"],
            @[@"PARAMÈTRES PC", @"Options", @"Paramètres PC…", @"Résolution de sortie",
              @"Échelle interne", @"Anticrénelage", @"Langue du jeu", @"Plein écran", @"Synchronisation verticale",
              @"Corriger les lignes de polygones", @"Indicateur Metal", @"Désactivé", @"FXAA intense",
              @"Les changements s’appliquent au redémarrage.", @"Enregistrer", @"Enregistrer et redémarrer", @"Retour",
              @"Paramètres enregistrés.", @"Modifier les commandes…", @"Afficher les sauvegardes", @"Afficher les journaux",
              @"1× · fluide", @"2× · détaillé"],
            @[@"AJUSTES DE PC", @"Opciones", @"Ajustes de PC…", @"Resolución de salida",
              @"Escalado interno", @"Antialiasing", @"Idioma del juego", @"Pantalla completa",
              @"Sincronización vertical", @"Corregir líneas de polígonos", @"HUD de rendimiento de Metal",
              @"Desactivado", @"FXAA intenso", @"Los cambios se aplican al reiniciar.", @"Guardar",
              @"Guardar y reiniciar", @"Volver", @"Ajustes guardados.", @"Editar controles…",
              @"Mostrar partidas", @"Mostrar registros", @"1× · fluido", @"2× · mayor detalle"],
            @[@"IMPOSTAZIONI PC", @"Opzioni", @"Impostazioni PC…", @"Risoluzione di uscita",
              @"Scala interna", @"Antialiasing", @"Lingua del gioco", @"Schermo intero", @"Sincronizzazione verticale",
              @"Correggi linee dei poligoni", @"HUD prestazioni Metal", @"Disattivato", @"FXAA intenso",
              @"Le modifiche si applicano al riavvio.", @"Salva", @"Salva e riavvia", @"Indietro",
              @"Impostazioni salvate.", @"Modifica comandi…", @"Mostra salvataggi", @"Mostra registri",
              @"1× · fluido", @"2× · dettagliato"]
        ];
    });
    return translations[DRActiveLanguage() - 1][key];
}
