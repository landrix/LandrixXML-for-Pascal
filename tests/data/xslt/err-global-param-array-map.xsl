<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a global parameter with "as" and a default select: a map inside an
     array converted to xs:string gives the error of atomizing (FOTY0013),
     not the type error of the parameter -->
<xsl:param name="p" as="xs:string" select="[map{}]"/>
<xsl:template match="/"><out><xsl:value-of select="$p"/></out></xsl:template>
</xsl:stylesheet>
