<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- parameter-document of xsl:output: its parameters take precedence over
     the attributes, its character map replaces the declaration's (as
     Saxon) -->
<xsl:output parameter-document="_parameter-document.xml" method="html" indent="no" use-character-maps="m"/>
<xsl:character-map name="m">
  <xsl:output-character character="x" string="Y"/>
  <xsl:output-character character="z" string="Z"/>
</xsl:character-map>
<xsl:template match="/"><a><b>xz</b></a><a/></xsl:template>
</xsl:stylesheet>
