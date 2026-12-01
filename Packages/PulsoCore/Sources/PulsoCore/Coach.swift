import Foundation

public struct CoachInput: Sendable {
    public var recovery: Int?
    public var zone: Zone?
    public var acwr: Double?
    public var sleepDebtMinutes: Double?
    public var routineName: String?
    public var trainedToday: Bool
    public var proteinLeft: Int?
    public var hour: Int
    public var calibrating: Bool
    public var bedtime: String?
    public var restDay: Bool
    public var creatineDone: Bool?

    public init(recovery: Int? = nil, zone: Zone? = nil, acwr: Double? = nil, sleepDebtMinutes: Double? = nil,
                routineName: String? = nil, trainedToday: Bool = false, proteinLeft: Int? = nil,
                hour: Int, calibrating: Bool = false, bedtime: String? = nil, restDay: Bool = false, creatineDone: Bool? = nil) {
        self.restDay = restDay
        self.creatineDone = creatineDone
        self.recovery = recovery
        self.zone = zone
        self.acwr = acwr
        self.sleepDebtMinutes = sleepDebtMinutes
        self.routineName = routineName
        self.trainedToday = trainedToday
        self.proteinLeft = proteinLeft
        self.hour = hour
        self.calibrating = calibrating
        self.bedtime = bedtime
    }
}

/// One short, clear recommendation for the "Hoy" card. Rules only, no AI cost.
public enum Coach {
    public static func message(_ i: CoachInput) -> String {
        let first: String
        let routine = i.routineName ?? "tu rutina"

        if i.calibrating && i.recovery == nil {
            first = "Estoy aprendiendo tus números. Duerme con el reloj puesto."
        } else if i.hour >= 21, let debt = i.sleepDebtMinutes, debt >= 60 {
            first = "Debes \(Sleep.format(minutes: debt)) de sueño. Duérmete a las \(i.bedtime ?? "22:30")."
        } else if i.trainedToday {
            first = i.hour >= 19 ? "Buen entreno. Ahora a recuperar: cena con proteína." : "Buen entreno hoy."
        } else if i.restDay {
            first = "Hoy descansas. Come todo tu plan y duérmete antes de las 23:30."
        } else if i.zone == .red {
            first = "Recuperación baja (\(i.recovery ?? 0) %). Hoy técnica ligera o descanso."
        } else if let r = i.acwr, r > 1.5 {
            first = "Llevas mucha carga esta semana. Baja el volumen hoy."
        } else if i.zone == .amber {
            first = "Recuperación media: \(routine), sin llegar al fallo."
        } else if i.zone == .green {
            first = "Recuperación alta: hoy toca \(routine). Dale pesado."
        } else {
            first = "Hoy toca \(routine)."
        }

        let creatine = i.creatineDone == false && i.hour >= 10
        guard let left = i.proteinLeft, left > 15 else { return creatine ? first + " Falta tu creatina." : first }
        let tail = creatine ? " y tu creatina." : "."
        if i.hour >= 17 && left >= 60 { return first + " Vas atrasado: faltan \(left) g de proteína" + tail }
        return first + " Te faltan \(left) g de proteína" + tail
    }
}
