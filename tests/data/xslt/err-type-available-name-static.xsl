<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- type-available() with a string that is no EQName in a static expression: XTDE1428 -->
<xsl:template match="/"><r><xsl:if test="true()" use-when="type-available('1x')">x</xsl:if></r></xsl:template>
</xsl:stylesheet>
