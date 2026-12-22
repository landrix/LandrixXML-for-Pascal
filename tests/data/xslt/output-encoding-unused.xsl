<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an encoding this serializer does not write, overridden by an
     xsl:output of higher precedence: not used, no error -->
<xsl:import href="_output-encoding-unused.xsl"/>
<xsl:output encoding="ISO-8859-1"/>
<xsl:template match="/"><a>&#xE9;</a></xsl:template>
</xsl:stylesheet>
