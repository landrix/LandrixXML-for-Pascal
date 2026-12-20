<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- two underscores are no shadow attribute: XTSE0090 -->
<xsl:template match="/"><r><xsl:value-of __select="1" select="2"/></r></xsl:template>
</xsl:stylesheet>
