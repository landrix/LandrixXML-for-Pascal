<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- static parameters supplied before loading (static-parameters-supplied.params): the supplied value at load time and at run time -->
<xsl:param name="text" static="yes" select="'default'"/>
<xsl:param name="number" static="yes" as="xs:integer" select="1"/>
<xsl:param name="required" static="yes" required="yes"/>
<xsl:param name="sequence" static="yes" select="()"/>
<xsl:variable name="derived" static="yes" select="$number + 1"/>
<xsl:template match="/">
<r text="{$text}" number="{$number}" required="{$required}" sequence="{$sequence}" derived="{$derived}" _kind="{$text}">
<xsl:value-of _select="'{$text}'"/>
<used xsl:use-when="$number = 5"/>
<unused xsl:use-when="$number = 1"/>
</r>
</xsl:template>
</xsl:stylesheet>
