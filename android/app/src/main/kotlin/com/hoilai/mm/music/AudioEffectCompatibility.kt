package com.hoilai.mm.music

internal object AudioEffectCompatibility {
    fun supportsVolumeNormalization(
        sdkInt: Int,
        manufacturer: String,
        brand: String,
        model: String,
        device: String
    ): Boolean {
        if (sdkInt < 28) return false
        // Reported speaker noise with DynamicsProcessing on Xiaomi 14 Ultra.
        // Keep the workaround scoped to this device, including regional SKUs.
        val normalizedManufacturer = manufacturer.trim().lowercase()
        val normalizedBrand = brand.trim().lowercase()
        val normalizedModel = model.trim().lowercase()
        val normalizedDevice = device.trim().lowercase()
        val isXiaomi = normalizedManufacturer == "xiaomi" ||
            normalizedBrand == "xiaomi"
        val is14Ultra = normalizedDevice == "aurora" ||
            normalizedModel == "xiaomi 14 ultra" ||
            normalizedModel == "24030pn60c" ||
            normalizedModel == "24030pn60g"
        return !(isXiaomi && is14Ultra)
    }
}
