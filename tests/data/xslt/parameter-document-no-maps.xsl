<!-- an empty output:use-character-maps of a parameter document replaces
     the character map of the output definition -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<xsl:output use-character-maps="m" parameter-document="_parameter-document-no-maps.xml"/>
<xsl:character-map name="m"><xsl:output-character character="x" string="Y"/></xsl:character-map>
<xsl:template match="/"><o>x</o></xsl:template>
</xsl:stylesheet>
