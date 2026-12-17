package com.akszy.jwgl.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AkszyRSATest {
    @Test
    fun rsaMatchesServerVectorBitForBit() {
        val modulus = "b8339c34b8e19441095c4aebf64e4abd0eb150584a96fb2999b95c0f8ad649f9" +
            "0da64003aa442acf0640c77c701cff38d7ab71b9cbc16abd91ee3b4944665d0b" +
            "5d731137b5d6114429576cc16e8467cc430697965ab15ef915f2ce203bfd72cf" +
            "3d9d3a7b89e212dc5e76e3fcee07047a0fbf0331d943aabdddac9f249d7c6bb5"
        val expected = "77e0f0329f782c723b01fcc83334722c18dd58708503c370326208270a0a4d0b" +
            "6a3b326eac5826c51de17205212c2148fb9dd7025e00d6c8872229f711cd6c2c" +
            "0ad51f2d0836ae3d761d646d87b559c8102aae46534b4454de5da94924cb55d5" +
            "b4e311592cffc13d0c1602de785d976826796f08632f34e1367515c0aa46355e"
        val actual = AkszyRSA.encryptPassword("Abc123!@#", modulus, "10001")
        assertEquals(expected, actual)
        assertFalse(actual.startsWith("0"))
    }

    @Test
    fun fuzzySearchSupportsSubsequenceAndTokens() {
        assertTrue(FuzzySearch.matches("调课 申请", listOf("教师调课申请查询")))
        assertTrue(FuzzySearch.matches("个人课", listOf("个人课表查询")))
        assertFalse(FuzzySearch.matches("毕业", listOf("教师调课申请")))
    }

    @Test
    fun safetyLockProtectsWritePaths() {
        assertTrue(SafetyLock.isProtectedWriteAction("/jsxsd/kbxx/jstksq_save"))
        assertTrue(SafetyLock.isProtectedWriteAction("/jsxsd/grsz/grsz_xgmm"))
        assertFalse(SafetyLock.isProtectedWriteAction("/jsxsd/jskb/jskb_list.do"))
    }
}
