package com.hoilai.mm.music

import org.junit.Assert.*
import org.junit.Test

class AudioEffectCompatibilityTest {
    private fun supported(
        model: String = "Pixel 8",
        device: String = "shiba",
        manufacturer: String = "Google",
        brand: String = "google",
        sdk: Int = 35
    ) = AudioEffectCompatibility.supportsVolumeNormalization(
        sdk, manufacturer, brand, model, device
    )

    @Test fun blocksXiaomi14UltraRegionalModelsAndDeviceName() {
        assertFalse(supported("24030PN60C", "aurora", "Xiaomi", "Xiaomi"))
        assertFalse(supported("24030PN60G", "unknown", "Xiaomi", "Xiaomi"))
        assertFalse(supported("Xiaomi 14 Ultra", "unknown", "Xiaomi", "Xiaomi"))
        assertFalse(supported("unknown", "AURORA", "XIAOMI", "xiaomi"))
        assertFalse(supported("24030PN60C", "unknown", "unknown", "Xiaomi"))
    }

    @Test fun preservesOtherDevicesIncludingOtherXiaomiModels() {
        assertTrue(supported())
        assertTrue(supported("Xiaomi 14", "houji", "Xiaomi", "Xiaomi"))
        assertTrue(supported("unknown", "aurora", "Other", "Other"))
    }

    @Test fun requiresAndroidPieForDynamicsProcessing() {
        assertFalse(supported(sdk = 27))
        assertTrue(supported(sdk = 28))
    }
}
