<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- forwards compatible processing: an attribute the instruction does not
     define is ignored with its value -->
<xsl:template match="/"><out><xsl:if version="4.0" test="true()" type="foo"><ok/></xsl:if><xsl:value-of version="4.0" select="1" validation="strict" type="bar"/></out></xsl:template>
</xsl:stylesheet>
