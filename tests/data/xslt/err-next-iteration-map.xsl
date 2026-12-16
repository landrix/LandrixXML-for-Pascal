<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- xsl:next-iteration: FOTY0013 for a map inside an array -->
<xsl:template match="/"><out><xsl:iterate select="1 to 2"><xsl:param name="p" as="xs:string" select="''"/>
  <xsl:value-of select="$p"/><xsl:next-iteration><xsl:with-param name="p" select="[map{}]"/></xsl:next-iteration>
</xsl:iterate></out></xsl:template>
</xsl:stylesheet>
