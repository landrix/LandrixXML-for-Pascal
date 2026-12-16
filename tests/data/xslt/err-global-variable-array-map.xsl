<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a global variable with "as" and select: a map inside an array
     converted to xs:string gives the error of atomizing (FOTY0013), not
     the type error of the variable -->
<xsl:variable name="v" as="xs:string" select="[map{}]"/>
<xsl:template match="/"><out><xsl:value-of select="$v"/></out></xsl:template>
</xsl:stylesheet>
