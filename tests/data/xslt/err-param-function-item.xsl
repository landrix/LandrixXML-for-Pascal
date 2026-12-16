<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a function item converted to xs:string: FOTY0013 -->
<xsl:template match="/"><xsl:call-template name="f"><xsl:with-param name="p" select="abs#1"/></xsl:call-template></xsl:template>
<xsl:template name="f"><xsl:param name="p" as="xs:string"/><out><xsl:value-of select="$p"/></out></xsl:template>
</xsl:stylesheet>
